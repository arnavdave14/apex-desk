import 'dart:io';
import 'package:flutter/material.dart';
import '../../utils/firebase_stub.dart';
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

  String get _monthYearDocId => DateFormat('MMMM yyyy').format(_selectedMonth);

  Map<String, String> _getDayDetails(
    Map<String, dynamic>? dayData,
    String status,
  ) {
    if (status == 'H') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': 'Holiday / Weekend',
      };
    } else if (status == 'A') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': 'Absent',
      };
    } else if (status == 'L') {
      return <String, String>{
        'clockIn': '--:--',
        'clockOut': '--:--',
        'work': '0h 0m',
        'break': '0 min',
        'title': 'On Leave',
      };
    }

    return <String, String>{
      'clockIn': (dayData?['clockIn'] ?? '09:30 AM').toString(),
      'clockOut': (dayData?['clockOut'] ?? '06:30 PM').toString(),
      'work': (dayData?['workingHours'] ?? '8h 30m').toString(),
      'break': (dayData?['breakTime'] ?? '30 min').toString(),
      'title': status == 'T' ? 'Late Arrival' : 'Present',
    };
  }

  Future<void> _exportCSV(
    List<Map<String, dynamic>> employees,
    Map<String, dynamic> attendanceMap,
    int daysInMonth,
  ) async {
    setState(() {
      _isExporting = true;
      _exportMessage = null;
    });
    try {
      final rows = <List<dynamic>>[
        [
          'Employee Name',
          'Department',
          'Total Present',
          'Total Absent',
          'Total Leave',
          'Total Late',
        ],
      ];

      for (var emp in employees) {
        final empId = emp['id'] as String;
        final name = emp['name'] as String;
        final dept = emp['dept'] as String;
        final empAtt = attendanceMap[empId] ?? {};

        int present = 0, absent = 0, leave = 0, late = 0;
        for (int d = 1; d <= daysInMonth; d++) {
          final dow = DateTime(
            _selectedMonth.year,
            _selectedMonth.month,
            d,
          ).weekday;
          final dayData = empAtt['$d'] as Map<String, dynamic>?;
          final defaultStatuses = [
            'P',
            'P',
            'P',
            'P',
            'A',
            'P',
            'L',
            'P',
            'P',
            'T',
          ];
          final nameCode = name.isEmpty ? 0 : name.codeUnitAt(0);
          String status =
              dayData?['status'] ??
              ((dow == DateTime.saturday || dow == DateTime.sunday)
                  ? 'H'
                  : defaultStatuses[(nameCode + d) % defaultStatuses.length]);

          if (status == 'P') present++;
          if (status == 'A') absent++;
          if (status == 'L') leave++;
          if (status == 'T') late++;
        }
        rows.add([name, dept, present, absent, leave, late]);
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

  Future<void> _exportPDF(
    List<Map<String, dynamic>> employees,
    Map<String, dynamic> attendanceMap,
    int daysInMonth,
  ) async {
    setState(() {
      _isExporting = true;
      _exportMessage = null;
    });
    try {
      final pdf = pw.Document();
      final headers = [
        'Name',
        'Department',
        'Present',
        'Absent',
        'Leave',
        'Late',
      ];
      final dataRows = <List<String>>[];

      for (var emp in employees) {
        final empId = emp['id'] as String;
        final name = emp['name'] as String;
        final dept = emp['dept'] as String;
        final empAtt = attendanceMap[empId] ?? {};

        int present = 0, absent = 0, leave = 0, late = 0;
        for (int d = 1; d <= daysInMonth; d++) {
          final dow = DateTime(
            _selectedMonth.year,
            _selectedMonth.month,
            d,
          ).weekday;
          final dayData = empAtt['$d'] as Map<String, dynamic>?;
          final defaultStatuses = [
            'P',
            'P',
            'P',
            'P',
            'A',
            'P',
            'L',
            'P',
            'P',
            'T',
          ];
          final nameCode = name.isEmpty ? 0 : name.codeUnitAt(0);
          String status =
              dayData?['status'] ??
              ((dow == DateTime.saturday || dow == DateTime.sunday)
                  ? 'H'
                  : defaultStatuses[(nameCode + d) % defaultStatuses.length]);

          if (status == 'P') present++;
          if (status == 'A') absent++;
          if (status == 'L') leave++;
          if (status == 'T') late++;
        }
        dataRows.add([
          name,
          dept,
          present.toString(),
          absent.toString(),
          leave.toString(),
          late.toString(),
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
      case 'L':
        bg = kWarning;
        label = 'Leave';
        break;
      case 'T':
        bg = kWarning;
        label = 'Late';
        break;
      case 'H':
        bg = kTextMuted;
        label = 'Holiday';
        break;
      default:
        bg = kTextMuted;
        label = s;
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

  void _openEmployeeMonthlyDetails(
    BuildContext context,
    String empId,
    String empName,
    String dept,
    Map<String, dynamic> attendanceDocs,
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
        final kBg = isDark
            ? const Color(0xFF0F172A)
            : AppColors.backgroundLight;
        final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
        final kBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
        final kAccent = const Color(0xFF6366F1);
        final kSuccess = const Color(0xFF10B981);
        final kTextPrim = isDark
            ? const Color(0xFFF1F5F9)
            : AppColors.textPrimaryLight;
        final kTextMuted = isDark
            ? const Color(0xFF94A3B8)
            : AppColors.textSecondaryLight;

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
          final dayData = attendanceDocs[dayKey] as Map<String, dynamic>?;
          final dow = DateTime(
            _selectedMonth.year,
            _selectedMonth.month,
            day,
          ).weekday;
          final status =
              dayData?['status'] ??
              ((dow == DateTime.saturday || dow == DateTime.sunday)
                  ? 'H'
                  : 'P');
          final details = _getDayDetails(dayData, status);
          final dateStr = DateFormat(
            'dd MMM (EEE)',
          ).format(DateTime(_selectedMonth.year, _selectedMonth.month, day));
          final overtime = dayData?['overtime'] as String? ?? '--';
          return (day, dateStr, status, details, overtime, dayData);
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
                                  '$dept  ·  $_monthYearDocId',
                                  style: TextStyle(
                                    color: kTextMuted,
                                    fontSize: 12,
                                  ),
                                ),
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
                        thumbVisibility: true,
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
                              _,
                              dateStr,
                              status,
                              details,
                              overtime,
                              dayData,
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
                                                details['clockIn']!,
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
                                                details['clockOut']!,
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
                                                details['work']!,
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
                                                details['break']!,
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
                                              dayData?['location'] ??
                                                  (isHoliday
                                                      ? 'N/A'
                                                      : 'Office - Main Building, Floor 3'),
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: kTextPrim,
                                              ),
                                            ),
                                            const Spacer(),
                                            if (dayData?['device'] != null ||
                                                !isHoliday) ...[
                                              Icon(
                                                LucideIcons.smartphone,
                                                size: 14,
                                                color: kTextMuted,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                dayData?['device'] ??
                                                    'Biometric Scanner #4',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: kTextPrim,
                                                ),
                                              ),
                                            ],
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

    final List<Map<String, dynamic>> employeesList = providerEmployees
        .map<Map<String, dynamic>>(
          (e) => {'id': e.id, 'name': e.name, 'dept': e.department},
        )
        .toList();

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('attendance')
          .where('monthYear', isEqualTo: _monthYearDocId)
          .snapshots(),
      builder: (context, attSnapshot) {
        Map<String, Map<String, dynamic>> attendanceMap = {};
        if (attSnapshot.hasData) {
          for (var doc in attSnapshot.data!.docs) {
            final data = doc.data();
            final empId = data['employeeId'] ?? '';
            final daysMap = data['days'] as Map<String, dynamic>? ?? {};
            attendanceMap[empId] = daysMap;
          }
        }

        int totalPresent = 0, totalAbsent = 0, totalLeave = 0, totalLate = 0;

        for (var emp in employeesList) {
          final empId = emp['id'] as String;
          final name = emp['name'] as String;
          final empAtt = attendanceMap[empId] ?? {};

          for (int d = 1; d <= daysInMonth; d++) {
            final dow = DateTime(
              _selectedMonth.year,
              _selectedMonth.month,
              d,
            ).weekday;
            final dayData = empAtt['$d'] as Map<String, dynamic>?;

            final defaultStatuses = [
              'P',
              'P',
              'P',
              'P',
              'A',
              'P',
              'L',
              'P',
              'P',
              'T',
            ];
            final nameCode = name.isEmpty ? 0 : name.codeUnitAt(0);
            String status =
                dayData?['status'] ??
                ((dow == DateTime.saturday || dow == DateTime.sunday)
                    ? 'H'
                    : defaultStatuses[(nameCode + d) % defaultStatuses.length]);

            if (status == 'P') totalPresent++;
            if (status == 'A') totalAbsent++;
            if (status == 'L') totalLeave++;
            if (status == 'T') totalLate++;
          }
        }

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Attendance Tracking',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Monthly attendance report for all employees.',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.surfaceDark : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.grey.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(LucideIcons.chevronLeft),
                          onPressed: () => setState(
                            () => _selectedMonth = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month - 1,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            DateFormat('MMMM yyyy').format(_selectedMonth),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.chevronRight),
                          onPressed: () => setState(
                            () => _selectedMonth = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month + 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Export Buttons
                  if (_isExporting)
                    const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _exportCSV(
                            employeesList,
                            attendanceMap,
                            daysInMonth,
                          ),
                          icon: const Icon(
                            LucideIcons.fileSpreadsheet,
                            size: 16,
                          ),
                          label: const Text('CSV'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: () => _exportPDF(
                            employeesList,
                            attendanceMap,
                            daysInMonth,
                          ),
                          icon: const Icon(LucideIcons.fileText, size: 16),
                          label: const Text('PDF'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                ],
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

              // Summary Cards & Legend Single Row
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 1200;

                  Widget buildSummaryCardsGroup() {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _summaryCard(
                          'Present',
                          totalPresent.toString(),
                          AppColors.success,
                          LucideIcons.userCheck,
                          isDark,
                        ),
                        const SizedBox(width: 12),
                        _summaryCard(
                          'Absent',
                          totalAbsent.toString(),
                          AppColors.error,
                          LucideIcons.userX,
                          isDark,
                        ),
                        const SizedBox(width: 12),
                        _summaryCard(
                          'On Leave',
                          totalLeave.toString(),
                          AppColors.warning,
                          LucideIcons.calendarOff,
                          isDark,
                        ),
                        const SizedBox(width: 12),
                        _summaryCard(
                          'Late',
                          totalLate.toString(),
                          AppColors.info,
                          LucideIcons.clock,
                          isDark,
                        ),
                      ],
                    );
                  }

                  if (isWide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        buildSummaryCardsGroup(),
                        const Spacer(),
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
                    child: PremiumDataTable(
                        isDark: isDark,
                        fixedLeftColumns: 2,
                        minWidth:
                            200.0 + 130.0 + (daysInMonth * 32.0) + (3 * 40.0),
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
                            final dow = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month,
                              day,
                            ).weekday;
                            final isWeekend =
                                dow == DateTime.saturday ||
                                dow == DateTime.sunday;
                            return DataColumn2(
                              size: ColumnSize.S,
                              label: Center(
                                child: Text(
                                  '$day',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: isWeekend ? Colors.grey : null,
                                  ),
                                ),
                              ),
                            );
                          }),
                          const DataColumn2(
                            size: ColumnSize.S,
                            label: Center(
                              child: Text(
                                'P',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.success,
                                ),
                              ),
                            ),
                          ),
                          const DataColumn2(
                            size: ColumnSize.S,
                            label: Center(
                              child: Text(
                                'A',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.error,
                                ),
                              ),
                            ),
                          ),
                          const DataColumn2(
                            size: ColumnSize.S,
                            label: Center(
                              child: Text(
                                '%',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                        ],
                        rows: employeesList.map((emp) {
                          final empId = emp['id'] as String;
                          final name = emp['name'] as String;
                          final dept = emp['dept'] as String;

                          final empAtt = attendanceMap[empId] ?? {};

                          int present = 0;
                          int absent = 0;
                          int workingDays = 0;

                          for (int d = 1; d <= daysInMonth; d++) {
                            final dow = DateTime(
                              _selectedMonth.year,
                              _selectedMonth.month,
                              d,
                            ).weekday;
                            final dayData =
                                empAtt['$d'] as Map<String, dynamic>?;

                            final defaultStatuses = [
                              'P',
                              'P',
                              'P',
                              'P',
                              'A',
                              'P',
                              'L',
                              'P',
                              'P',
                              'T',
                            ];
                            final nameCode = name.isEmpty
                                ? 0
                                : name.codeUnitAt(0);
                            String status =
                                dayData?['status'] ??
                                ((dow == DateTime.saturday ||
                                        dow == DateTime.sunday)
                                    ? 'H'
                                    : defaultStatuses[(nameCode + d) %
                                          defaultStatuses.length]);

                            if (status != 'H') {
                              workingDays++;
                              if (status == 'P' || status == 'T') {
                                present++;
                              }
                              if (status == 'A') absent++;
                            }
                          }

                          final percent = workingDays > 0
                              ? (present / workingDays * 100).toStringAsFixed(0)
                              : '0';

                          return DataRow(
                            cells: [
                              DataCell(
                                InkWell(
                                  onTap: () => _openEmployeeMonthlyDetails(
                                    context,
                                    empId,
                                    name,
                                    dept,
                                    empAtt,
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
                                            name.isNotEmpty ? name[0] : 'E',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              color: AppColors.primary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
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
                                    dept,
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
                                final dow = DateTime(
                                  _selectedMonth.year,
                                  _selectedMonth.month,
                                  day,
                                ).weekday;
                                final dayData =
                                    empAtt['$day'] as Map<String, dynamic>?;

                                final defaultStatuses = [
                                  'P',
                                  'P',
                                  'P',
                                  'P',
                                  'A',
                                  'P',
                                  'L',
                                  'P',
                                  'P',
                                  'T',
                                ];
                                String status =
                                    dayData?['status'] ??
                                    ((dow == DateTime.saturday ||
                                            dow == DateTime.sunday)
                                        ? 'H'
                                        : defaultStatuses[(name.codeUnitAt(0) +
                                                  day) %
                                              defaultStatuses.length]);

                                return DataCell(
                                  _attendanceCell(status, name, day, dayData),
                                );
                              }),

                              DataCell(
                                Center(
                                  child: Text(
                                    '$present',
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
                                    '$absent',
                                    style: const TextStyle(
                                      color: AppColors.error,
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
                                      color: int.parse(percent) >= 80
                                          ? AppColors.success.withValues(
                                              alpha: 0.1,
                                            )
                                          : AppColors.error.withValues(
                                              alpha: 0.1,
                                            ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$percent%',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: int.parse(percent) >= 80
                                            ? AppColors.success
                                            : AppColors.error,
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
          ),
        );
      },
    );
  }

  Widget _attendanceCell(
    String status,
    String empName,
    int day,
    Map<String, dynamic>? dayData, {
    bool showTooltip = true,
  }) {
    Color bg;
    Color text;
    switch (status) {
      case 'P':
        bg = AppColors.success.withValues(alpha: 0.15);
        text = AppColors.success;
        break;
      case 'A':
        bg = AppColors.error.withValues(alpha: 0.15);
        text = AppColors.error;
        break;
      case 'L':
        bg = AppColors.warning.withValues(alpha: 0.15);
        text = AppColors.warning;
        break;
      case 'T':
        bg = AppColors.info.withValues(alpha: 0.15);
        text = AppColors.info;
        break;
      case 'H':
        bg = Colors.grey.withValues(alpha: 0.1);
        text = Colors.grey;
        break;
      default:
        bg = Colors.transparent;
        text = Colors.grey;
    }

    final cellWidget = SizedBox(
      width: 26,
      child: Container(
        height: 26,
        width: 26,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: Text(
            status,
            style: TextStyle(
              color: text,
              fontSize: 10,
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
          width: 180,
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
                        : status == 'T'
                        ? LucideIcons.clock
                        : LucideIcons.calendar,
                    color: text,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    details['title']!,
                    style: TextStyle(
                      color: text,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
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
              Text(
                "Break: ${details['break']}",
                style: const TextStyle(color: Colors.white, fontSize: 11),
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
    bool isDark,
  ) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? color.withValues(alpha: 0.3)
              : color.withValues(alpha: 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(width: 14),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendCard(bool isDark) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? const Color(0xFF334155)
              : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _legendItem('P', 'Present', AppColors.success),
          const SizedBox(width: 14),
          _legendItem('A', 'Absent', AppColors.error),
          const SizedBox(width: 14),
          _legendItem('L', 'Leave', AppColors.warning),
          const SizedBox(width: 14),
          _legendItem('T', 'Late', AppColors.info),
          const SizedBox(width: 14),
          _legendItem('H', 'Holiday', Colors.grey),
          const SizedBox(width: 14),
          _legendItem('O', 'Overtime', const Color(0xFF8B5CF6)),
        ],
      ),
    );
  }

  Widget _legendItem(String code, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Center(
            child: Text(
              code,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}
