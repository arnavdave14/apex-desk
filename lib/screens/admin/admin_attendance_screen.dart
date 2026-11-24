import 'dart:io';
import 'package:flutter/material.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../theme/app_colors.dart';
import 'admin_employees_screen.dart' show employeesProvider;
import '../../widgets/premium/premium_data_table.dart';
import 'package:data_table_2/data_table_2.dart';
import 'package:project_office/utils/workspace_utils.dart';
import '../../models/attendance_model.dart';
import '../../models/monthly_sheet_model.dart';
import '../../services/attendance_service.dart';
import '../../widgets/dialogs/delete_confirmation_dialog.dart';
import '../../widgets/premium/toast_service.dart';

class AdminAttendanceScreen extends ConsumerStatefulWidget {
  final String? targetId;

  const AdminAttendanceScreen({super.key, this.targetId});

  @override
  ConsumerState<AdminAttendanceScreen> createState() =>
      _AdminAttendanceScreenState();
}

class _AdminAttendanceScreenState extends ConsumerState<AdminAttendanceScreen> {
  DateTime _selectedMonth = DateTime.now();
  bool _isExporting = false;
  String? _exportMessage;
  int _selectedViewTab = 0; // 0: Monthly Sheet, 1: Regularization
  List<AttendanceCorrectionModel> _regularizations = [];
  bool _loadingRegularizations = false;
  List<WfhRequestModel> _wfhRequests = [];
  bool _loadingWfh = false;
  String _selectedCorrectionFilter = 'PENDING';
  String _selectedCategory = 'ALL'; // 'ALL', 'REGULARIZATION', 'WFH'

  MonthlySheetResponse? _monthlySheetData;
  bool _loadingMonthlySheet = false;
  final ScrollController _horizontalTableScrollController = ScrollController();
  bool _hasScrolledToToday = false;

  @override
  void initState() {
    super.initState();
    _fetchAllRequests();
    _fetchMonthlySheet();
  }

  void _fetchAllRequests() {
    _fetchRegularizations();
    _fetchWfhRequests();
  }

  Future<void> _fetchMonthlySheet() async {
    setState(() => _loadingMonthlySheet = true);
    try {
      final service = AttendanceService();
      final monthStr = DateFormat('yyyy-MM').format(_selectedMonth);
      final res = await service.getMonthlySheet(monthStr);
      if (mounted) {
        setState(() {
          _monthlySheetData = res;
          _loadingMonthlySheet = false;
          _hasScrolledToToday = false;
        });
        _scrollToTodayIfNeeded();
      }
    } catch (e) {
      debugPrint("Error fetching monthly sheet: $e");
      if (mounted) setState(() => _loadingMonthlySheet = false);
    }
  }

  void _scrollToTodayIfNeeded() {
    if (_hasScrolledToToday) return;
    if (_monthlySheetData == null || _monthlySheetData!.employees.isEmpty) return;
    final now = DateTime.now();
    if (_selectedMonth.year == now.year && _selectedMonth.month == now.month) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_horizontalTableScrollController.hasClients) return;
        // Each day column is ~32px, left fixed columns are ~330px
        final targetOffset = ((now.day - 3).clamp(0, 31) * 32.0);
        _horizontalTableScrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
        _hasScrolledToToday = true;
      });
    }
  }

  Future<void> _fetchRegularizations() async {
    setState(() => _loadingRegularizations = true);
    try {
      final service = AttendanceService();
      final list = await service.getRegularizationRequests(
        status: _selectedCorrectionFilter == 'ALL'
            ? null
            : _selectedCorrectionFilter,
      );
      if (mounted) {
        setState(() {
          _regularizations = list;
          _loadingRegularizations = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRegularizations = false);
    }
  }

  Future<void> _fetchWfhRequests() async {
    setState(() => _loadingWfh = true);
    try {
      final service = AttendanceService();
      final list = await service.getWfhRequests(
        status: _selectedCorrectionFilter == 'ALL'
            ? null
            : _selectedCorrectionFilter,
      );
      if (mounted) {
        setState(() {
          _wfhRequests = list;
          _loadingWfh = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingWfh = false);
    }
  }

  Future<void> _reviewRegularization(int id, String action) async {
    final noteCtrl = TextEditingController();
    final isApprove = action == 'APPROVE';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
            isApprove ? 'Approve Regularization' : 'Reject Regularization'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Are you sure you want to $action this request? Attendance will be automatically recalculated server-side.'),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Review Note (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isApprove ? AppColors.success : AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final service = AttendanceService();
    final error = await service.reviewRegularizationRequest(
      id,
      action: action,
      reviewNote: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
    );

    if (mounted) {
      if (error != null) {
        ToastService.error(context, error);
      } else {
        ToastService.success(
          context,
          'Request $action successfully. Attendance updated.',
        );
        _fetchRegularizations();
        _fetchMonthlySheet();
      }
    }
  }

  Future<void> _reviewWfh(int id, String action) async {
    final noteCtrl = TextEditingController();
    final isApprove = action == 'APPROVE';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isApprove ? 'Approve WFH Session' : 'Reject WFH Session'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to $action this WFH attendance session? Employee will be marked as ${isApprove ? "Present" : "Rejected WFH"}.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Review Note (Optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: isApprove ? AppColors.success : AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final service = AttendanceService();
    final error = await service.reviewWfhRequest(
      id,
      action: action,
      reviewNote: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
    );

    if (mounted) {
      if (error != null) {
        ToastService.error(context, error);
      } else {
        ToastService.success(
          context,
          'WFH session $action successfully. Attendance updated.',
        );
        _fetchAllRequests();
        _fetchMonthlySheet();
      }
    }
  }

  Future<void> _deleteRegularization(int id) async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete Request',
      message: 'Are you sure you want to delete this regularization request?',
    );

    if (confirmed != true) return;

    final service = AttendanceService();
    final error = await service.deleteRegularizationRequest(id);

    if (mounted) {
      if (error != null) {
        ToastService.error(context, error);
      } else {
        ToastService.success(context, 'Request deleted successfully.');
        _fetchRegularizations();
        _fetchMonthlySheet();
      }
    }
  }

  Future<void> _deleteWfh(int id) async {
    final confirmed = await showDeleteConfirmationDialog(
      context,
      title: 'Delete WFH Request',
      message: 'Are you sure you want to delete this WFH request?',
    );

    if (confirmed != true) return;

    final service = AttendanceService();
    final error = await service.deleteWfhRequest(id);

    if (mounted) {
      if (error != null) {
        ToastService.error(context, error);
      } else {
        ToastService.success(context, 'WFH request deleted successfully.');
        _fetchWfhRequests();
        _fetchMonthlySheet();
      }
    }
  }

  String _formatDojShort(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '--';
    final parsed = DateTime.tryParse(iso.split('T').first);
    if (parsed == null) return iso;
    return DateFormat('dd MMM yy').format(parsed);
  }

  String _formatPayDays(double val) =>
      val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);

  String _formatCurrency(double amount) {
    final rounded = amount.round();
    final str = rounded.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
    return '₹$str';
  }

  String get _monthYearDocId => DateFormat('MMMM yyyy').format(_selectedMonth);

  Map<String, String> _getDayDetails(
    MonthlyDayAttendanceItem? dayData,
    String status,
  ) {
    if (dayData != null) {
      String title = 'Present';
      if (status == 'DOJ') {
        title = 'Date of Joining (Pre-DOJ)';
      } else if (status == 'HD') {
        title = 'Half Day (0.5d)';
      } else if (status == 'LT' || status == 'T') {
        title = 'Late Arrival (${dayData.lateMinutes}m late)';
      } else if (status == 'L') {
        title = 'On Leave';
      } else if (status == 'A') {
        title = 'Absent';
      } else if (status == 'H' || status == 'WO') {
        title = status == 'H' ? 'Office Holiday' : 'Weekly Off (Weekend)';
      } else if (status == 'O') {
        title = 'Present + Overtime';
      } else if (status == '--') {
        title = 'Upcoming Scheduled Day';
      }

      return <String, String>{
        'clockIn': dayData.clockIn.isNotEmpty ? dayData.clockIn : '--:--',
        'clockOut': dayData.clockOut.isNotEmpty ? dayData.clockOut : '--:--',
        'work': dayData.workingHours.isNotEmpty
            ? dayData.workingHours
            : (status == 'P' ? '8h 0m' : '--'),
        'break': '30 min',
        'title': title,
        'late': dayData.lateMinutes > 0 ? '${dayData.lateMinutes} mins' : '',
        'overtime': dayData.overtimeMinutes > 0
            ? '+${dayData.overtimeMinutes} mins'
            : '',
        'wfh': dayData.isWfh ? 'Work From Home' : '',
        'regularized': dayData.isRegularized ? 'Regularized' : '',
        'note': dayData.note,
      };
    }

    if (status == 'H' || status == 'WO') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': status == 'H' ? 'Office Holiday' : 'Weekly Off (Weekend)',
        'late': '',
        'overtime': '',
        'wfh': '',
        'regularized': '',
        'note': '',
      };
    } else if (status == 'A') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': 'Absent',
        'late': '',
        'overtime': '',
        'wfh': '',
        'regularized': '',
        'note': '',
      };
    } else if (status == 'L') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': 'On Leave',
        'late': '',
        'overtime': '',
        'wfh': '',
        'regularized': '',
        'note': '',
      };
    }

    return <String, String>{
      'clockIn': '--:--',
      'clockOut': '--:--',
      'work': '--',
      'break': '30 min',
      'title': (status == 'LT' || status == 'T') ? 'Late Arrival' : (status == 'HD' ? 'Half Day' : 'Present'),
      'late': '',
      'overtime': '',
      'wfh': '',
      'regularized': '',
      'note': '',
    };
  }

  Future<void> _exportCSV() async {
    setState(() {
      _isExporting = true;
      _exportMessage = null;
    });
    try {
      final rows = <List<dynamic>>[
        [
          'Employee Name',
          'Department',
          'DOJ',
          'Present (P)',
          'Absent (A)',
          'Half Day (HD)',
          'Leave (L)',
          'Late (LT)',
          'Month Working Days',
          'Payable Days',
          'Monthly Salary',
          'Payable Salary (Method A)',
          'Attendance %',
        ],
      ];

      final emps = _monthlySheetData?.employees ?? [];
      for (var emp in emps) {
        rows.add([
          emp.name,
          emp.department,
          _formatDojShort(emp.joiningDate),
          emp.totalPresent,
          emp.totalAbsent,
          emp.totalHalfDay,
          emp.totalLeave,
          emp.totalLate,
          emp.monthWorkingDays,
          emp.payableDays,
          emp.monthlySalary.toStringAsFixed(0),
          emp.calculatedSalary.toStringAsFixed(2),
          '${emp.attendancePercentage.toStringAsFixed(1)}%',
        ]);
      }

      final csvString = rows
          .map(
            (row) => row
                .map((e) => '"${e.toString().replaceAll('"', '""')}"')
                .join(','),
          )
          .join('\n');
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
        '${dir.path}/monthly_attendance_${DateFormat('yyyyMM').format(_selectedMonth)}.csv',
      );
      await file.writeAsString(csvString);
      setState(() {
        _exportMessage = 'CSV saved: ${file.path}';
      });
    } catch (e) {
      setState(() {
        _exportMessage = 'CSV export failed: $e';
      });
    } finally {
      setState(() {
        _isExporting = false;
      });
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) {
          setState(() {
            _exportMessage = null;
          });
        }
      });
    }
  }

  Future<void> _exportPDF() async {
    setState(() {
      _isExporting = true;
      _exportMessage = null;
    });
    try {
      final pdf = pw.Document();
      final headers = [
        'Name',
        'Dept',
        'DOJ',
        'P',
        'A',
        'L',
        'Payable',
        'EOM Salary',
        '%',
      ];
      final dataRows = <List<String>>[];

      final emps = _monthlySheetData?.employees ?? [];
      for (var emp in emps) {
        dataRows.add([
          emp.name,
          emp.department,
          _formatDojShort(emp.joiningDate),
          _formatPayDays(emp.totalPresent),
          emp.totalAbsent.toString(),
          emp.totalLeave.toString(),
          '${_formatPayDays(emp.payableDays)}/${emp.monthWorkingDays}d',
          _formatCurrency(emp.calculatedSalary),
          '${emp.attendancePercentage.toStringAsFixed(0)}%',
        ]);
      }

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          header: (pw.Context ctx) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Monthly Attendance Report - ${DateFormat('MMMM yyyy').format(_selectedMonth)}',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Generated on ${DateFormat('dd MMM, yyyy – hh:mm a').format(DateTime.now())}',
                style: const pw.TextStyle(fontSize: 10),
              ),
              pw.SizedBox(height: 12),
            ],
          ),
          build: (pw.Context ctx) => [
            pw.TableHelper.fromTextArray(
              headers: headers,
              data: dataRows,
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 10,
              ),
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellAlignment: pw.Alignment.centerLeft,
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
            ),
          ],
        ),
      );

      final dir = await getApplicationDocumentsDirectory();
      final file = File(
        '${dir.path}/monthly_attendance_${DateFormat('yyyyMM').format(_selectedMonth)}.pdf',
      );
      await file.writeAsBytes(await pdf.save());
      setState(() {
        _exportMessage = 'PDF saved: ${file.path}';
      });
    } catch (e) {
      setState(() {
        _exportMessage = 'PDF export failed: $e';
      });
    } finally {
      setState(() {
        _isExporting = false;
      });
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) {
          setState(() {
            _exportMessage = null;
          });
        }
      });
    }
  }

  // ── Status badge helper (used by the attendance detail dialog) ──────────
  Widget _statusBadge(String s) {
    const kSuccess = Color(0xFF10B981);
    const kWarning = Color(0xFFF59E0B);
    const kError = Color(0xFFEF4444);
    const kInfo = Color(0xFF3B82F6);
    const kTeal = Color(0xFF0D9488);
    const kPurple = Color(0xFF8B5CF6);
    const kTextMuted = Color(0xFF94A3B8);

    Color bg;
    String label;
    switch (s) {
      case 'P':
        bg = kSuccess;
        label = 'Present';
        break;
      case 'A':
        bg = kError;
        label = 'Absent';
        break;
      case 'HD':
        bg = kTeal;
        label = 'Half Day';
        break;
      case 'L':
        bg = kWarning;
        label = 'Leave';
        break;
      case 'LT':
      case 'T':
        bg = kInfo;
        label = 'Late (LT)';
        break;
      case 'H':
        bg = kTextMuted;
        label = 'Holiday';
        break;
      case 'O':
        bg = kPurple;
        label = 'Overtime';
        break;
      case 'DOJ':
        bg = const Color(0xFF6366F1);
        label = 'DOJ / Pre-Join';
        break;
      default:
        bg = kTextMuted;
        label = s == '--' ? 'Upcoming / NA' : s;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: bg.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(color: bg, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  void _showDirectAdminEditDialog(
    BuildContext context, {
    required String employeeId,
    required String employeeName,
    required String attendanceDate,
    required String displayDate,
    String? initialClockIn,
    String? initialClockOut,
    required String currentStatus,
    required VoidCallback onSaved,
  }) {
    TimeOfDay parseTime(String? timeStr, TimeOfDay fallback) {
      if (timeStr == null || timeStr.isEmpty || timeStr == '--:--') return fallback;
      try {
        final parts = timeStr.trim().split(':');
        if (parts.length >= 2) {
          int h = int.parse(parts[0]);
          final mParts = parts[1].split(' ');
          int m = int.parse(mParts[0]);
          if (mParts.length > 1) {
            final period = mParts[1].toUpperCase();
            if (period == 'PM' && h < 12) h += 12;
            if (period == 'AM' && h == 12) h = 0;
          }
          return TimeOfDay(hour: h, minute: m);
        }
      } catch (_) {}
      return fallback;
    }

    TimeOfDay selectedIn = parseTime(initialClockIn, const TimeOfDay(hour: 9, minute: 30));
    TimeOfDay selectedOut = parseTime(initialClockOut, const TimeOfDay(hour: 18, minute: 30));
    String selectedStatus = currentStatus.toUpperCase().contains('HALF')
        ? 'HALF_DAY'
        : (currentStatus.toUpperCase().contains('ABSENT') ? 'ABSENT' : 'PRESENT');
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (context, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(LucideIcons.pencil, color: Color(0xFF6366F1), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Edit Attendance - $employeeName',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Date: $displayDate ($attendanceDate)',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Clock In Time', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(context: context, initialTime: selectedIn);
                              if (picked != null) setDState(() => selectedIn = picked);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.clock, size: 14, color: Color(0xFF6366F1)),
                                  const SizedBox(width: 8),
                                  Text(selectedIn.format(context), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Clock Out Time', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(context: context, initialTime: selectedOut);
                              if (picked != null) setDState(() => selectedOut = picked);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                border: Border.all(color: Colors.grey.shade400),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.clock, size: 14, color: Color(0xFF10B981)),
                                  const SizedBox(width: 8),
                                  Text(selectedOut.format(context), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedStatus,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'PRESENT', child: Text('Present (Full Day)')),
                    DropdownMenuItem(value: 'HALF_DAY', child: Text('Half Day')),
                    DropdownMenuItem(value: 'ABSENT', child: Text('Absent')),
                    DropdownMenuItem(value: 'LEAVE', child: Text('On Leave')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDState(() => selectedStatus = val);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dCtx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      setDState(() => isSaving = true);
                      final inStr = '${selectedIn.hour.toString().padLeft(2, '0')}:${selectedIn.minute.toString().padLeft(2, '0')}:00';
                      final outStr = '${selectedOut.hour.toString().padLeft(2, '0')}:${selectedOut.minute.toString().padLeft(2, '0')}:00';
                      final err = await AttendanceService().directAdminEditAttendance(
                        employeeId: employeeId,
                        attendanceDate: attendanceDate,
                        punchIn: inStr,
                        punchOut: outStr,
                        status: selectedStatus,
                      );
                      if (context.mounted) {
                        Navigator.pop(dCtx);
                        if (err == null) {
                          ToastService.success(
                            context,
                            "Attendance updated successfully for $employeeName.",
                            title: 'Updated',
                            source: 'Attendance',
                          );
                          onSaved();
                        } else {
                          ToastService.error(
                            context,
                            err,
                            title: 'Update Failed',
                            source: 'Attendance',
                          );
                        }
                      }
                    },
              child: Text(isSaving ? 'Saving...' : 'Save Attendance'),
            ),
          ],
        ),
      ),
    );
  }

  void _openEmployeeMonthlyDetails(
    BuildContext context,
    String empId,
    String empName,
    String dept,
    MonthlySheetEmployee? empSheet,
  ) {
    final daysInMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + 1,
      0,
    ).day;
    final scrollController = ScrollController();

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        // ── Design tokens ──────────────────────────────────────
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final kBg =
            isDark ? const Color(0xFF0F172A) : AppColors.backgroundLight;
        final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
        final kBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
        final kAccent = const Color(0xFF6366F1);
        final kSuccess = const Color(0xFF10B981);
        final kTextPrim =
            isDark ? const Color(0xFFF1F5F9) : AppColors.textPrimaryLight;
        final kTextMuted =
            isDark ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;

        // Column header data: [label, flex]
        final headers = [
          ('Date', 2),
          ('Status', 1),
          ('Clock In', 2),
          ('Clock Out', 2),
          ('Working Hours', 2),
          ('Break', 1),
          ('Overtime', 1),
        ];

        // Build row data list
        final rows = List.generate(daysInMonth, (index) {
          final day = index + 1;
          final dayKey = '$day';
          final dayItem = empSheet?.days[dayKey];
          final dow = DateTime(
            _selectedMonth.year,
            _selectedMonth.month,
            day,
          ).weekday;
          final isWeekend = (dow == DateTime.saturday || dow == DateTime.sunday);
          final status = dayItem?.status ?? (isWeekend ? 'H' : '--');
          final clockIn = dayItem?.clockIn ?? '--:--';
          final clockOut = dayItem?.clockOut ?? '--:--';
          final work = dayItem?.workingHours ?? '--';
          const breakStr = '30 min';
          final overtime = (dayItem != null && dayItem.overtimeMinutes > 0)
              ? '+${dayItem.overtimeMinutes}m'
              : '--';
          final dateStr = DateFormat(
            'dd MMM (EEE)',
          ).format(DateTime(_selectedMonth.year, _selectedMonth.month, day));
          return (day, dateStr, status, clockIn, clockOut, work, breakStr, overtime, dayItem);
        });

        return LayoutBuilder(
          builder: (lCtx, constraints) {
            // Dialog fills up to 92% of screen width, capped at 1000px, min 700px
            final dialogW = (constraints.maxWidth * 0.92).clamp(700.0, 1000.0);

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 32,
              ),
              child: Container(
                width: dialogW,
                // Max height = 85% of screen
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.85,
                ),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: kBorder.withValues(alpha: 0.6)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 32,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // ── Header ────────────────────────────────────────────
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: kAccent.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                empName.isNotEmpty
                                    ? empName[0].toUpperCase()
                                    : 'E',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: kAccent,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  empName,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: kTextPrim,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  empSheet != null
                                      ? '$dept  ·  $_monthYearDocId  ·  DOJ: ${_formatDojShort(empSheet.joiningDate)}'
                                      : '$dept  ·  $_monthYearDocId',
                                  style: TextStyle(
                                    color: kTextMuted,
                                    fontSize: 12,
                                  ),
                                ),
                                if (empSheet != null && empSheet.monthlySalary > 0) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        'Monthly: ${_formatCurrency(empSheet.monthlySalary)}',
                                        style: TextStyle(fontSize: 11.5, color: kTextMuted, fontWeight: FontWeight.w500),
                                      ),
                                      Text(
                                        'Working Days: ${_formatPayDays(empSheet.payableDays)} / ${empSheet.monthWorkingDays}',
                                        style: TextStyle(fontSize: 11.5, color: kAccent, fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        'Daily Rate: ${_formatCurrency(empSheet.dailyRate)}',
                                        style: TextStyle(fontSize: 11.5, color: kTextMuted, fontWeight: FontWeight.w500),
                                      ),
                                      Text(
                                        'Payable EOM Salary: ${_formatCurrency(empSheet.calculatedSalary)}',
                                        style: TextStyle(fontSize: 11.5, color: kSuccess, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(LucideIcons.x, color: kTextMuted),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                    Divider(height: 1, color: kBorder.withValues(alpha: 0.5)),

                    // ── Table header ──────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 11,
                      ),
                      color: kBg.withValues(alpha: 0.5),
                      child: Row(
                        children: headers
                            .map(
                              (h) => Expanded(
                                flex: h.$2,
                                child: Text(
                                  h.$1,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: kTextMuted,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    Divider(height: 1, color: kBorder.withValues(alpha: 0.5)),

                    // ── Table rows ────────────────────────────────────────
                    Flexible(
                      child: Scrollbar(
                        controller: scrollController,
                        child: ListView.separated(
                          controller: scrollController,
                          padding: EdgeInsets.zero,
                          itemCount: rows.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: kBorder.withValues(alpha: 0.25),
                          ),
                          itemBuilder: (_, i) {
                            final (
                              dayNum,
                              dateStr,
                              status,
                              clockIn,
                              clockOut,
                              work,
                              breakStr,
                              overtime,
                              dayItem,
                            ) = rows[i];
                            final isHoliday = status == 'H';
                            bool isExpanded = false;
                            return StatefulBuilder(
                              builder: (context, setState) {
                                return Column(
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          isExpanded = !isExpanded;
                                        });
                                      },
                                      child: Container(
                                        color: isHoliday
                                            ? kBg.withValues(alpha: 0.3)
                                            : (isExpanded
                                                ? kAccent.withValues(
                                                    alpha: 0.05,
                                                  )
                                                : Colors.transparent),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            // Date
                                            Expanded(
                                              flex: headers[0].$2,
                                              child: Text(
                                                dateStr,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isHoliday
                                                      ? kTextMuted
                                                      : kTextPrim,
                                                ),
                                              ),
                                            ),
                                            // Status badge
                                            Expanded(
                                              flex: headers[1].$2,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: _statusBadge(status),
                                              ),
                                            ),
                                            // Clock In
                                            Expanded(
                                              flex: headers[2].$2,
                                              child: Text(
                                                clockIn,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isHoliday
                                                      ? kTextMuted
                                                      : kTextPrim,
                                                ),
                                              ),
                                            ),
                                            // Clock Out
                                            Expanded(
                                              flex: headers[3].$2,
                                              child: Text(
                                                clockOut,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isHoliday
                                                      ? kTextMuted
                                                      : kTextPrim,
                                                ),
                                              ),
                                            ),
                                            // Working Hours
                                            Expanded(
                                              flex: headers[4].$2,
                                              child: Text(
                                                work,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isHoliday
                                                      ? kTextMuted
                                                      : kTextPrim,
                                                ),
                                              ),
                                            ),
                                            // Break
                                            Expanded(
                                              flex: headers[5].$2,
                                              child: Text(
                                                breakStr,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: isHoliday
                                                      ? kTextMuted
                                                      : kTextPrim,
                                                ),
                                              ),
                                            ),
                                            // Overtime
                                            Expanded(
                                              flex: headers[6].$2,
                                              child: Text(
                                                overtime,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: overtime == '--'
                                                      ? kTextMuted
                                                      : kSuccess,
                                                ),
                                              ),
                                            ),
                                            Icon(
                                              isExpanded
                                                  ? Icons.keyboard_arrow_up
                                                  : Icons.keyboard_arrow_down,
                                              size: 16,
                                              color: kTextMuted,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (isExpanded)
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: kBg.withValues(alpha: 0.15),
                                          border: Border(
                                            left: BorderSide(
                                              color: kAccent,
                                              width: 3,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              LucideIcons.mapPin,
                                              size: 14,
                                              color: kTextMuted,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              dayItem?.isWfh == true
                                                  ? 'Work From Home (Remote)'
                                                  : (isHoliday
                                                      ? 'Holiday / Weekend'
                                                      : 'Office - Floor 3'),
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: kTextPrim,
                                              ),
                                            ),
                                            const Spacer(),
                                            Icon(
                                              LucideIcons.smartphone,
                                              size: 14,
                                              color: kTextMuted,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              dayItem?.isRegularized == true
                                                  ? 'Regularized by Admin'
                                                  : (dayItem != null && dayItem.note.isNotEmpty
                                                      ? dayItem.note
                                                      : (isHoliday ? 'Holiday / Off' : 'Biometric Machine #1')),
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: kTextPrim,
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: kAccent,
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                                minimumSize: Size.zero,
                                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                              ),
                                              icon: const Icon(LucideIcons.pencil, size: 12),
                                              label: const Text('Edit Punch', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                              onPressed: () {
                                                _showDirectAdminEditDialog(
                                                  context,
                                                  employeeId: empId,
                                                  employeeName: empName,
                                                  attendanceDate: '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}-${dayNum.toString().padLeft(2, '0')}',
                                                  displayDate: dateStr,
                                                  initialClockIn: clockIn != '--:--' ? clockIn : null,
                                                  initialClockOut: clockOut != '--:--' ? clockOut : null,
                                                  currentStatus: status != '--' && status != 'H' ? status : 'PRESENT',
                                                  onSaved: () {
                                                    Navigator.pop(ctx);
                                                    _fetchMonthlySheet();
                                                  },
                                                );
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),

                    // ── Footer ────────────────────────────────────────────
                    Divider(height: 1, color: kBorder.withValues(alpha: 0.5)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$daysInMonth days  ·  $_monthYearDocId',
                            style: TextStyle(color: kTextMuted, fontSize: 12),
                          ),
                          TextButton.icon(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(LucideIcons.x, size: 14),
                            label: const Text('Close'),
                            style: TextButton.styleFrom(
                              foregroundColor: kTextMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysInMonth = DateTime(
      _selectedMonth.year,
      _selectedMonth.month + 1,
      0,
    ).day;

    final providerEmployees = ref.watch(employeesProvider);

    final summary = _monthlySheetData?.summary;
    final totalPresentStr = summary != null
        ? (summary.totalPresent % 1 == 0
            ? summary.totalPresent.toInt().toString()
            : summary.totalPresent.toString())
        : '0';
    final totalAbsentStr =
        summary != null ? summary.totalAbsent.toString() : '0';
    final totalLeaveStr = summary != null
        ? (summary.totalLeave % 1 == 0
            ? summary.totalLeave.toInt().toString()
            : summary.totalLeave.toString())
        : '0';
    final totalLateStr = summary != null ? summary.totalLate.toString() : '0';

    final List<MonthlySheetEmployee> sheetEmployees =
        _monthlySheetData?.employees ??
            providerEmployees
                .map(
                  (e) => MonthlySheetEmployee(
                    employeeId: e.id,
                    userId: int.tryParse(e.id) ?? 0,
                    name: e.name,
                    department: e.department,
                    joiningDate: null,
                    totalPresent: 0,
                    totalAbsent: 0,
                    totalLeave: 0,
                    totalLate: 0,
                    totalHalfDay: 0,
                    totalOvertime: 0,
                    totalWorkingDays: 0,
                    attendancePercentage: 0,
                    days: {},
                  ),
                )
                .toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Header
          LayoutBuilder(
            builder: (context, constraints) {
              final titleWidget = Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.primary.withValues(alpha: 0.2)
                          : const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? AppColors.primary.withValues(alpha: 0.3)
                            : const Color(0xFFE0E7FF),
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        LucideIcons.calendarDays,
                        color: Color(0xFF6366F1),
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Attendance Tracking',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Monthly attendance report and regularization requests.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                      ),
                    ],
                  ),
                ],
              );

              final pendingRequestsCount = _regularizations
                      .where((r) => r.status == "PENDING")
                      .length +
                  _wfhRequests
                      .where((w) => w.wfhStatus == "PENDING")
                      .length;

              final segmentedToggle = SizedBox(
                width: 380,
                child: _AnimatedTabToggle(
                  selectedIndex: _selectedViewTab,
                  onChanged: (val) {
                    setState(() => _selectedViewTab = val);
                    if (_selectedViewTab == 1) _fetchAllRequests();
                  },
                  pendingCount: pendingRequestsCount,
                  isDark: isDark,
                ),
              );

              final monthPicker = Container(
                height: 42,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      iconSize: 16,
                      padding: EdgeInsets.zero,
                      hoverColor: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                      splashColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      highlightColor: Colors.transparent,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 40,
                      ),
                      icon: Icon(
                        LucideIcons.chevronLeft,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      onPressed: () {
                        setState(
                          () => _selectedMonth = DateTime(
                            _selectedMonth.year,
                            _selectedMonth.month - 1,
                          ),
                        );
                        _fetchMonthlySheet();
                      },
                    ),
                    SizedBox(
                      width: 135,
                      child: Center(
                        child: Text(
                          DateFormat('MMMM yyyy').format(_selectedMonth),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      iconSize: 16,
                      padding: EdgeInsets.zero,
                      hoverColor: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                      splashColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      highlightColor: Colors.transparent,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 40,
                      ),
                      icon: Icon(
                        LucideIcons.chevronRight,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      onPressed: () {
                        setState(
                          () => _selectedMonth = DateTime(
                            _selectedMonth.year,
                            _selectedMonth.month + 1,
                          ),
                        );
                        _fetchMonthlySheet();
                      },
                    ),
                  ],
                ),
              );

              final refreshButton = Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceDark : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: IconButton(
                  tooltip: 'Refresh Attendance Data',
                  iconSize: 16,
                  padding: EdgeInsets.zero,
                  onPressed:
                      _loadingMonthlySheet ? null : () => _fetchMonthlySheet(),
                  icon: _loadingMonthlySheet
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          LucideIcons.refreshCw,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                ),
              );

              final shiftBadge = (_monthlySheetData != null)
                  ? Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.surfaceDark : Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Icon(
                            LucideIcons.clock,
                            size: 14,
                            color: Color(0xFF6366F1),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Shift: ${_monthlySheetData!.shiftStart} - ${_monthlySheetData!.shiftEnd} (${_monthlySheetData!.graceMinutes}m grace)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink();

              final exportControls = _isExporting
                  ? const SizedBox(
                      height: 42,
                      width: 42,
                      child: Center(
                        child: SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _exportCSV(),
                          icon: const Icon(
                            LucideIcons.fileSpreadsheet,
                            size: 16,
                            color: Color(0xFF10B981),
                          ),
                          label: const Text(
                            'CSV',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: Color(0xFF10B981),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            fixedSize: const Size.fromHeight(42),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            side: BorderSide(
                              color: const Color(0xFF10B981)
                                  .withValues(alpha: 0.5),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            backgroundColor:
                                isDark ? Colors.transparent : Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () => _exportPDF(),
                          icon: const Icon(
                            LucideIcons.fileText,
                            size: 16,
                            color: Color(0xFFEF4444),
                          ),
                          label: const Text(
                            'PDF',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: Color(0xFFEF4444),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            fixedSize: const Size.fromHeight(42),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            side: BorderSide(
                              color: const Color(0xFFEF4444)
                                  .withValues(alpha: 0.5),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            backgroundColor:
                                isDark ? Colors.transparent : Colors.white,
                          ),
                        ),
                      ],
                    );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  titleWidget,
                  const SizedBox(height: 16),
                  if (constraints.maxWidth < 1180)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: segmentedToggle,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            monthPicker,
                            refreshButton,
                            if (_monthlySheetData != null) shiftBadge,
                            exportControls,
                          ],
                        ),
                      ],
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: segmentedToggle),
                        const SizedBox(width: 12),
                        if (_monthlySheetData != null) ...[
                          shiftBadge,
                          const SizedBox(width: 10),
                        ],
                        monthPicker,
                        const SizedBox(width: 8),
                        refreshButton,
                        const SizedBox(width: 10),
                        exportControls,
                      ],
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (_exportMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: _exportMessage!.contains('failed')
                    ? AppColors.error.withValues(alpha: 0.1)
                    : AppColors.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _exportMessage!.contains('failed')
                      ? AppColors.error.withValues(alpha: 0.3)
                      : AppColors.success.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _exportMessage!.contains('failed')
                        ? LucideIcons.alertCircle
                        : LucideIcons.checkCircle,
                    size: 14,
                    color: _exportMessage!.contains('failed')
                        ? AppColors.error
                        : AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _exportMessage!,
                    style: TextStyle(
                      color: _exportMessage!.contains('failed')
                          ? AppColors.error
                          : AppColors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),

          if (_selectedViewTab == 1)
            _buildRegularizationView(isDark)
          else ...[
            // Summary Cards & Legend Single Row
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 1350;

                Widget buildSummaryCardsGroup({bool expandCards = false}) {
                  final cards = [
                    _summaryCard(
                      'Present',
                      totalPresentStr,
                      const Color(0xFF10B981),
                      LucideIcons.userCheck,
                      isDark,
                      isExpanded: expandCards,
                    ),
                    _summaryCard(
                      'Absent',
                      totalAbsentStr,
                      const Color(0xFFEF4444),
                      LucideIcons.userX,
                      isDark,
                      isExpanded: expandCards,
                    ),
                    _summaryCard(
                      'On Leave',
                      totalLeaveStr,
                      const Color(0xFFF59E0B),
                      LucideIcons.calendarOff,
                      isDark,
                      isExpanded: expandCards,
                    ),
                    _summaryCard(
                      'Late (LT)',
                      totalLateStr,
                      const Color(0xFF3B82F6),
                      LucideIcons.clock,
                      isDark,
                      isExpanded: expandCards,
                    ),
                  ];

                  if (expandCards) {
                    return Row(
                      children: cards
                          .map((c) => Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: c,
                                ),
                              ))
                          .toList(),
                    );
                  }

                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: cards
                        .map((c) => Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: c,
                            ))
                        .toList(),
                  );
                }

                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                          child: buildSummaryCardsGroup(expandCards: true)),
                      const SizedBox(width: 12),
                      _legendCard(isDark),
                    ],
                  );
                } else {
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        buildSummaryCardsGroup(),
                        const SizedBox(width: 18),
                        _legendCard(isDark),
                      ],
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 20),

            // Table Grid
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: (_loadingMonthlySheet && _monthlySheetData == null)
                      ? const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 12),
                              Text(
                                'Loading monthly attendance sheet...',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        )
                      : sheetEmployees.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    LucideIcons.users,
                                    size: 42,
                                    color: isDark
                                        ? Colors.white30
                                        : Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No Employees Found',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : const Color(0xFF334155),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Add employees in the Employees section to view monthly attendance.',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: isDark
                                          ? Colors.white38
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  OutlinedButton.icon(
                                    onPressed: _fetchMonthlySheet,
                                    icon: const Icon(LucideIcons.refreshCw,
                                        size: 14),
                                    label: const Text('Refresh'),
                                  ),
                                ],
                              ),
                            )
                          : PremiumDataTable(
                          isDark: isDark,
                          fixedLeftColumns: 2,
                          horizontalMargin: 12,
                          columnSpacing: 8,
                          horizontalScrollController:
                              _horizontalTableScrollController,
                          minWidth: 200.0 +
                              130.0 +
                              (daysInMonth * 34.0) +
                              (4 * 44.0) +
                              74.0 +
                              96.0,
                          columns: [
                            const DataColumn2(
                              fixedWidth: 200,
                              label: Text(
                                'Employee',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            const DataColumn2(
                              fixedWidth: 130,
                              label: Text(
                                'Department',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            ...List.generate(daysInMonth, (i) {
                              final day = i + 1;
                              final date = DateTime(
                                _selectedMonth.year,
                                _selectedMonth.month,
                                day,
                              );
                              final isWeekend =
                                  date.weekday == DateTime.saturday ||
                                      date.weekday == DateTime.sunday;
                              final isHoliday = _monthlySheetData?.holidayDays
                                      .contains(day) ??
                                  false;
                              final now = DateTime.now();
                              final isToday = now.year == _selectedMonth.year &&
                                  now.month == _selectedMonth.month &&
                                  now.day == day;

                              Widget dayLabel;
                              if (isToday) {
                                dayLabel = Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF6366F1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '$day',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                );
                              } else {
                                dayLabel = Text(
                                  '$day',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: (isWeekend || isHoliday)
                                        ? AppColors.error
                                        : (isDark
                                            ? Colors.white70
                                            : Colors.black87),
                                  ),
                                );
                              }

                              return DataColumn2(
                                fixedWidth: 32,
                                headingRowAlignment: MainAxisAlignment.center,
                                label: dayLabel,
                                tooltip: isHoliday
                                    ? 'Office Holiday'
                                    : (isToday ? 'Today' : null),
                              );
                            }),
                            const DataColumn2(
                              fixedWidth: 42,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                'P',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.success,
                                ),
                              ),
                              tooltip: 'Total Present Days',
                            ),
                            const DataColumn2(
                              fixedWidth: 42,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                'A',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.error,
                                ),
                              ),
                              tooltip: 'Total Absent Days',
                            ),
                            const DataColumn2(
                              fixedWidth: 42,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                'LT',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF3B82F6),
                                ),
                              ),
                              tooltip: 'Total Late Days (LT)',
                            ),
                            const DataColumn2(
                              fixedWidth: 48,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                '%',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                              tooltip: 'Attendance Percentage',
                            ),
                            const DataColumn2(
                              fixedWidth: 74,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                'Payable',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6366F1),
                                ),
                              ),
                              tooltip: 'Payable Days / Full Month Working Days',
                            ),
                            const DataColumn2(
                              fixedWidth: 96,
                              headingRowAlignment: MainAxisAlignment.center,
                              label: Text(
                                'EOM Salary',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.success,
                                ),
                              ),
                              tooltip: 'Method A Working-Day Prorated Salary',
                            ),
                          ],
                          rows: sheetEmployees.map((emp) {
                            final present = emp.totalPresent % 1 == 0
                                ? emp.totalPresent.toInt().toString()
                                : emp.totalPresent.toString();
                            final absent = emp.totalAbsent.toString();
                            final lateCount = emp.totalLate.toString();
                            final pctInt = emp.attendancePercentage.round();
                            final isGood = pctInt >= 80;

                            return DataRow(
                              cells: [
                                DataCell(
                                  InkWell(
                                    onTap: () => _openEmployeeMonthlyDetails(
                                      context,
                                      emp.employeeId,
                                      emp.name,
                                      emp.department,
                                      emp,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: SizedBox(
                                      width: 200,
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 14,
                                            backgroundColor: AppColors.primary
                                                .withValues(alpha: 0.15),
                                            child: Text(
                                              emp.name.isNotEmpty
                                                  ? emp.name[0].toUpperCase()
                                                  : 'E',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AppColors.primary,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  emp.name,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 13,
                                                    color: AppColors.primary,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                if (emp.joiningDate != null && emp.joiningDate!.isNotEmpty)
                                                  Text(
                                                    'DOJ: ${_formatDojShort(emp.joiningDate)}',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w500,
                                                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: 130,
                                    child: Text(
                                      emp.department,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                ...List.generate(daysInMonth, (i) {
                                  final day = i + 1;
                                  final dayKey = '$day';
                                  final dayItem = emp.days[dayKey];
                                  final dow = DateTime(
                                    _selectedMonth.year,
                                    _selectedMonth.month,
                                    day,
                                  ).weekday;
                                  final isWeekend = dow == DateTime.saturday ||
                                      dow == DateTime.sunday;
                                  final isHoliday = _monthlySheetData
                                          ?.holidayDays
                                          .contains(day) ??
                                      false;
                                  final rawStatus = dayItem?.status;
                                  final status = (rawStatus != null &&
                                          rawStatus != '--' &&
                                          rawStatus.isNotEmpty)
                                      ? rawStatus
                                      : (isHoliday
                                          ? 'H'
                                          : (isWeekend ? 'WO' : '--'));

                                  final now = DateTime.now();
                                  final isToday = now.year ==
                                          _selectedMonth.year &&
                                      now.month == _selectedMonth.month &&
                                      now.day == day;

                                  return DataCell(
                                    Center(
                                      child: Container(
                                        padding: isToday
                                            ? const EdgeInsets.all(2)
                                            : EdgeInsets.zero,
                                        decoration: isToday
                                            ? BoxDecoration(
                                                color: isDark
                                                    ? const Color(0xFF6366F1)
                                                        .withValues(alpha: 0.14)
                                                    : const Color(0xFF6366F1)
                                                        .withValues(alpha: 0.08),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              )
                                            : null,
                                        child: _attendanceCell(
                                          status,
                                          emp.name,
                                          day,
                                          dayItem,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                                DataCell(
                                  Center(
                                    child: Text(
                                      present,
                                      style: const TextStyle(
                                        color: AppColors.success,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Center(
                                    child: Text(
                                      absent,
                                      style: const TextStyle(
                                        color: AppColors.error,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Center(
                                    child: Text(
                                      lateCount,
                                      style: const TextStyle(
                                        color: Color(0xFF3B82F6),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isGood
                                            ? AppColors.success
                                                .withValues(alpha: 0.1)
                                            : AppColors.error
                                                .withValues(alpha: 0.1),
                                        borderRadius:
                                            BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${emp.attendancePercentage.toStringAsFixed(0)}%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isGood
                                              ? AppColors.success
                                              : AppColors.error,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Center(
                                    child: Text(
                                      emp.monthWorkingDays > 0
                                          ? '${_formatPayDays(emp.payableDays)}/${emp.monthWorkingDays}d'
                                          : '--',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF6366F1),
                                      ),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Center(
                                    child: Tooltip(
                                      message: emp.monthlySalary > 0
                                          ? 'Monthly: ${_formatCurrency(emp.monthlySalary)} · Rate: ${_formatCurrency(emp.dailyRate)}/day'
                                          : 'Monthly salary not configured',
                                      child: Text(
                                        emp.monthlySalary > 0
                                            ? _formatCurrency(emp.calculatedSalary)
                                            : '--',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: emp.monthlySalary > 0
                                              ? AppColors.success
                                              : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRegularizationView(bool isDark) {
    final showReg =
        _selectedCategory == 'ALL' || _selectedCategory == 'REGULARIZATION';
    final showWfh = _selectedCategory == 'ALL' || _selectedCategory == 'WFH';

    final regList = showReg ? _regularizations : <AttendanceCorrectionModel>[];
    final wfhList = showWfh ? _wfhRequests : <WfhRequestModel>[];
    final totalItems = regList.length + wfhList.length;
    final isLoading = _loadingRegularizations || _loadingWfh;

    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Controls Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  'Approvals & Requests',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                ),
                const SizedBox(width: 16),
                Flexible(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Category Filter
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildMiniCategoryTab('ALL', 'All Requests', isDark),
                            _buildMiniCategoryTab(
                                'WFH', '🏠 WFH (${_wfhRequests.length})', isDark),
                            _buildMiniCategoryTab(
                                'REGULARIZATION',
                                '📝 Regularization (${_regularizations.length})',
                                isDark),
                          ],
                        ),
                      ),
                      // Status Filters
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children:
                            ['ALL', 'PENDING', 'APPROVED', 'REJECTED'].map((filter) {
                          final isSelected = _selectedCorrectionFilter == filter;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label:
                                  Text(filter, style: const TextStyle(fontSize: 11)),
                              selected: isSelected,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                              selectedColor: AppColors.primary.withValues(alpha: 0.15),
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                color: isSelected
                                    ? AppColors.primary
                                    : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                              ),
                              showCheckmark: false,
                              onSelected: (selected) {
                                if (selected) {
                                  setState(() => _selectedCorrectionFilter = filter);
                                  _fetchAllRequests();
                                }
                              },
                            ),
                          );
                        }).toList(),
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.refreshCw, size: 18),
                        onPressed: _fetchAllRequests,
                        tooltip: 'Refresh Requests',
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : totalItems == 0
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.circleCheck,
                                size: 48,
                                color: AppColors.success.withValues(alpha: 0.5),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No ${_selectedCorrectionFilter.toLowerCase()} requests found.',
                                style: TextStyle(
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView(
                          children: [
                            // WFH Requests First
                            if (wfhList.isNotEmpty) ...[
                              ...wfhList.map(
                                  (item) => _buildWfhRequestCard(item, isDark)),
                            ],
                            // Regularization Requests
                            if (regList.isNotEmpty) ...[
                              ...regList.map((item) =>
                                  _buildRegularizationCard(item, isDark)),
                            ],
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniCategoryTab(String key, String label, bool isDark) {
    final isSelected = _selectedCategory == key;
    return InkWell(
      onTap: () => setState(() => _selectedCategory = key),
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                  ? AppColors.primary.withValues(alpha: 0.15)
                  : AppColors.primary.withValues(alpha: 0.05))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: isSelected
              ? Border.all(
                  color: AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38),
                  width: 1.0,
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    blurRadius: 4,
                  )
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            height: 1.15,
            leadingDistribution: TextLeadingDistribution.even,
            color: isSelected
                ? (isDark ? Colors.white : AppColors.primary)
                : (isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight),
          ),
        ),
      ),
    );
  }

  String _formatDisplayDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) return '--';
    if (rawDate.contains('T')) {
      return rawDate.split('T').first;
    }
    return rawDate;
  }

  String _formatDisplayTime(String? rawTime) {
    if (rawTime == null || rawTime.isEmpty || rawTime == '--') return '--';
    if (rawTime.contains('T')) {
      try {
        final dt = DateTime.parse(rawTime).toLocal();
        final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
        final minute = dt.minute.toString().padLeft(2, '0');
        final period = dt.hour >= 12 ? 'PM' : 'AM';
        return '$hour:$minute $period';
      } catch (_) {
        final parts = rawTime.split('T');
        if (parts.length > 1) {
          final timePart = parts[1].split('+').first.split('.').first;
          final subParts = timePart.split(':');
          if (subParts.length >= 2) {
            int hour = int.tryParse(subParts[0]) ?? 0;
            final period = hour >= 12 ? 'PM' : 'AM';
            hour = hour % 12 == 0 ? 12 : hour % 12;
            return '$hour:${subParts[1]} $period';
          }
        }
      }
    }
    return rawTime;
  }

  Widget _buildWfhRequestCard(WfhRequestModel item, bool isDark) {
    final isPending = item.wfhStatus == 'PENDING';
    final isApproved = item.wfhStatus == 'APPROVED';
    final statusColor = isPending
        ? AppColors.warning
        : (isApproved ? AppColors.success : AppColors.error);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon without colored background container
          const Icon(LucideIcons.home, color: Color(0xFF0284C7), size: 18),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        item.employeeName,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color:
                              isDark ? Colors.white : AppColors.textPrimaryLight,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        '🏠 WFH Session',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.department} • Date: ${_formatDisplayDate(item.attendanceDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'In: ${_formatDisplayTime(item.punchIn)} | Out: ${_formatDisplayTime(item.punchOut)}${item.workingHours.isNotEmpty ? " (${item.workingHours})" : ""}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 12),
                ),
                if (item.workSummary != null && item.workSummary!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    item.workSummary!,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              item.wfhStatus,
              style: TextStyle(
                color: statusColor,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (isPending) ...[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(LucideIcons.check, size: 12),
              label: const Text('Approve', style: TextStyle(fontSize: 11)),
              onPressed: () => _reviewWfh(item.id, 'APPROVE'),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(LucideIcons.x, size: 12),
              label: const Text('Reject', style: TextStyle(fontSize: 11)),
              onPressed: () => _reviewWfh(item.id, 'REJECT'),
            ),
          ],
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
            tooltip: 'Delete WFH Request',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => _deleteWfh(item.id),
          ),
        ],
      ),
    );
  }

  Widget _buildRegularizationCard(AttendanceCorrectionModel item, bool isDark) {
    final isPending = item.status == 'PENDING';
    final isApproved = item.status == 'APPROVED';
    final statusColor = isPending
        ? AppColors.warning
        : (isApproved ? AppColors.success : AppColors.error);

    final allEmps = ref.watch(employeesProvider);
    String displayName = (item.employeeName != null && item.employeeName!.isNotEmpty)
        ? item.employeeName!
        : '';
    if (displayName.isEmpty || displayName == item.employeeId) {
      final matches = allEmps
          .where((e) => e.id.toLowerCase() == item.employeeId.toLowerCase());
      if (matches.isNotEmpty && matches.first.name.isNotEmpty) {
        displayName = matches.first.name;
      } else {
        displayName = item.employeeId;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.05),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Icon without colored background container
          Icon(LucideIcons.user, color: statusColor, size: 18),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  displayName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: isDark ? Colors.white : AppColors.textPrimaryLight,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'ID: ${item.employeeId} • Date: ${_formatDisplayDate(item.attendanceDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'In: ${_formatDisplayTime(item.requestedPunchIn)} | Out: ${_formatDisplayTime(item.requestedPunchOut)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 12),
                ),
                if (item.reason.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Reason: ${item.reason}',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: statusColor.withValues(alpha: 0.3)),
            ),
            child: Text(
              item.status,
              style: TextStyle(
                color: statusColor,
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (isPending) ...[
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(LucideIcons.check, size: 12),
              label: const Text('Approve', style: TextStyle(fontSize: 11)),
              onPressed: () => _reviewRegularization(item.id, 'APPROVE'),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error),
                shape: const StadiumBorder(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(LucideIcons.x, size: 12),
              label: const Text('Reject', style: TextStyle(fontSize: 11)),
              onPressed: () => _reviewRegularization(item.id, 'REJECT'),
            ),
          ] else if (item.reviewedBy != null && item.reviewedBy!.isNotEmpty) ...[
            Text(
              'By: ${item.reviewedBy}',
              style: TextStyle(
                fontSize: 10,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
            tooltip: 'Delete Request',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: () => _deleteRegularization(item.id),
          ),
        ],
      ),
    );
  }

  Widget _attendanceCell(
    String status,
    String empName,
    int day,
    MonthlyDayAttendanceItem? dayData, {
    bool showTooltip = true,
  }) {
    Color bg;
    Color text;
    BoxBorder? border;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    switch (status) {
      case 'P':
        bg = AppColors.success.withValues(alpha: 0.15);
        text = AppColors.success;
        border = Border.all(
          color: AppColors.success.withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'A':
        bg = AppColors.error.withValues(alpha: 0.15);
        text = AppColors.error;
        border = Border.all(
          color: AppColors.error.withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'HD':
        bg = const Color(0xFF0D9488).withValues(alpha: 0.15);
        text = const Color(0xFF0D9488);
        border = Border.all(
          color: const Color(0xFF0D9488).withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'L':
        bg = AppColors.warning.withValues(alpha: 0.15);
        text = AppColors.warning;
        border = Border.all(
          color: AppColors.warning.withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'LT':
      case 'T':
        bg = AppColors.info.withValues(alpha: 0.15);
        text = AppColors.info;
        border = Border.all(
          color: AppColors.info.withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'WO':
      case 'H':
        bg = isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF1F5F9);
        text = isDark ? Colors.white70 : const Color(0xFF64748B);
        border = Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.09)
              : const Color(0xFFCBD5E1),
          width: 0.8,
        );
        break;
      case 'O':
        bg = const Color(0xFF8B5CF6).withValues(alpha: 0.15);
        text = const Color(0xFF8B5CF6);
        border = Border.all(
          color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      case 'DOJ':
        bg = const Color(0xFF6366F1).withValues(alpha: 0.14);
        text = const Color(0xFF6366F1);
        border = Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.35),
          width: 0.8,
        );
        break;
      default:
        // Elegant structured placeholder card for upcoming / blank dates
        bg = isDark
            ? Colors.white.withValues(alpha: 0.03)
            : const Color(0xFFF8FAFC);
        text = isDark
            ? Colors.white.withValues(alpha: 0.20)
            : const Color(0xFF94A3B8);
        border = Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFE2E8F0),
          width: 0.8,
        );
    }

    final displayLabel = (status == 'T' || status == 'LT')
        ? 'LT'
        : (status == '--' ? '—' : status);

    final cellWidget = SizedBox(
      width: 28,
      child: Container(
        height: 26,
        width: 28,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
          border: border,
        ),
        child: Center(
          child: Text(
            displayLabel,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: text,
              fontSize: displayLabel.length >= 3
                  ? 8
                  : (displayLabel.length > 1 ? 9 : 10),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );

    if (!showTooltip) return cellWidget;

    final details = _getDayDetails(dayData, status);

    return Tooltip(
      decoration: const BoxDecoration(color: Colors.transparent),
      preferBelow: false,
      richMessage: WidgetSpan(
        child: Container(
          width: 200,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E2D),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: text.withValues(alpha: 0.5)),
            boxShadow: const [
              BoxShadow(
                color: Colors.black45,
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    status == 'P'
                        ? LucideIcons.checkCircle
                        : status == 'A'
                            ? LucideIcons.xCircle
                            : (status == 'LT' || status == 'T')
                                ? LucideIcons.clock
                                : (status == 'HD'
                                    ? LucideIcons.hourglass
                                    : LucideIcons.calendar),
                    color: text,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      details['title']!,
                      style: TextStyle(
                        color: text,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                "Clock In: ${details['clockIn']}",
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
              Text(
                "Clock Out: ${details['clockOut']}",
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
              Text(
                "Working Hours: ${details['work']}",
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
              if (details['late'] != null && details['late']!.isNotEmpty)
                Text(
                  "Late by: ${details['late']}",
                  style:
                      const TextStyle(color: Color(0xFF93C5FD), fontSize: 11),
                ),
              if (details['overtime'] != null && details['overtime']!.isNotEmpty)
                Text(
                  "Overtime: ${details['overtime']}",
                  style:
                      const TextStyle(color: Color(0xFFC084FC), fontSize: 11),
                ),
              if (details['wfh'] != null && details['wfh']!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    "🏠 ${details['wfh']}",
                    style: const TextStyle(
                      color: Color(0xFF67E8F9),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (details['regularized'] != null &&
                  details['regularized']!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    "✏️ ${details['regularized']}",
                    style: const TextStyle(
                      color: Color(0xFFFDE047),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (details['note'] != null && details['note']!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    details['note']!,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      child: cellWidget,
    );
  }

  Widget _summaryCard(
    String label,
    String value,
    Color color,
    IconData icon,
    bool isDark, {
    bool isExpanded = false,
  }) {
    return _KpiPillCard(
      label: label,
      value: value,
      color: color,
      icon: icon,
      isDark: isDark,
      isExpanded: isExpanded,
    );
  }

  Widget _legendCard(bool isDark) {
    final dividerColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.1 : 0.02),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _legendItem('P', 'Present', const Color(0xFF10B981), isDark),
          _legendDivider(dividerColor),
          _legendItem('A', 'Absent', const Color(0xFFEF4444), isDark),
          _legendDivider(dividerColor),
          _legendItem('HD', 'Half Day', const Color(0xFF0D9488), isDark),
          _legendDivider(dividerColor),
          _legendItem('L', 'Leave', const Color(0xFFF59E0B), isDark),
          _legendDivider(dividerColor),
          _legendItem('LT', 'Late', const Color(0xFF3B82F6), isDark),
          _legendDivider(dividerColor),
          _legendItem('H', 'Holiday', const Color(0xFF6B7280), isDark),
          _legendDivider(dividerColor),
          _legendItem('O', 'Overtime', const Color(0xFF8B5CF6), isDark),
          _legendDivider(dividerColor),
          _legendItem('DOJ', 'Joined / Pre-DOJ', const Color(0xFF6366F1), isDark),
        ],
      ),
    );
  }

  Widget _legendDivider(Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Container(
        width: 1,
        height: 14,
        color: color,
      ),
    );
  }

  Widget _legendItem(String code, String label, Color color, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          code,
          style: TextStyle(
            color: color,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }
}

class _KpiPillCard extends StatefulWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  final bool isDark;
  final bool isExpanded;

  const _KpiPillCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    required this.isDark,
    this.isExpanded = false,
  });

  @override
  State<_KpiPillCard> createState() => _KpiPillCardState();
}

class _KpiPillCardState extends State<_KpiPillCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isDark
        ? (_isHovered
            ? widget.color.withValues(alpha: 0.4)
            : const Color(0xFF334155))
        : (_isHovered
            ? widget.color.withValues(alpha: 0.35)
            : const Color(0xFFE2E8F0));

    final bgColor = widget.isDark
        ? (_isHovered ? const Color(0xFF1E293B) : AppColors.cardDark)
        : (_isHovered ? const Color(0xFFF8FAFC) : Colors.white);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        height: 44,
        padding: EdgeInsets.symmetric(horizontal: widget.isExpanded ? 10 : 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: widget.isDark
                    ? (_isHovered ? 0.2 : 0.1)
                    : (_isHovered ? 0.05 : 0.02),
              ),
              blurRadius: _isHovered ? 6 : 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize:
                widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: widget.isExpanded
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: widget.color,
              ),
              const SizedBox(width: 8),
              Container(
                width: 1,
                height: 16,
                color: widget.isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: widget.isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                widget.value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: widget.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedTabToggle extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final int pendingCount;
  final bool isDark;

  const _AnimatedTabToggle({
    required this.selectedIndex,
    required this.onChanged,
    required this.pendingCount,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final activeBg = isDark
        ? AppColors.primary.withValues(alpha: 0.25)
        : const Color(0xFFEDE9FE);
    final borderColor = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFE2E8F0);

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeInOutCubic,
            alignment: selectedIndex == 0
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                margin: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  color: activeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => onChanged(0),
                  borderRadius: BorderRadius.circular(999),
                  hoverColor: Colors.transparent,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: selectedIndex == 0
                            ? const Color(0xFF6366F1)
                            : (isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.calendarDays,
                            size: 15,
                            color: selectedIndex == 0
                                ? const Color(0xFF6366F1)
                                : (isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 8),
                          const Text('Monthly Sheet'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => onChanged(1),
                  borderRadius: BorderRadius.circular(999),
                  hoverColor: Colors.transparent,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: selectedIndex == 1
                            ? const Color(0xFF6366F1)
                            : (isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.fileClock,
                            size: 15,
                            color: selectedIndex == 1
                                ? const Color(0xFF6366F1)
                                : (isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 8),
                          Text('Regularization & WFH ($pendingCount)'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
