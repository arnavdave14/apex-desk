import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../animations/fade_slide_transition.dart';
import '../../utils/firebase_stub.dart';
import 'package:intl/intl.dart';
import '../../providers/auth_provider.dart';

class LeaveScreen extends ConsumerStatefulWidget {
  const LeaveScreen({super.key});

  @override
  ConsumerState<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends ConsumerState<LeaveScreen> {
  String _selectedLeaveType = 'Casual Leave';
  DateTime? _fromDate;
  DateTime? _toDate;
  final _reasonCtrl = TextEditingController();
  bool _isSubmitting = false;

  final List<String> _leaveTypes = [
    'Casual Leave',
    'Sick Leave',
    'Earned Leave',
    'Maternity/Paternity Leave',
    'Unpaid Leave',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeSlideTransition(
              child: Text(
                "Apply Leave",
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Leave Balance Cards (dynamic)
            FadeSlideTransition(
              delay: const Duration(milliseconds: 100),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance
                          .collection('leave_requests')
                          .where(
                            'employeeId',
                            isEqualTo: ref
                                    .watch(currentUserProvider)
                                    .value
                                    ?.uid ??
                                'EMP001',
                          )
                          .where('status', isEqualTo: 'Approved')
                          .snapshots(),
                      builder: (context, snapshot) {
                        // Define total allowances per type
                        const totalAllowances = {
                          'Casual Leave': 12,
                          'Sick Leave': 8,
                          'Earned Leave': 15,
                          'Unpaid Leave': 0,
                        };
                        // Initialize used counts with realistic defaults
                        final usedCounts = {
                          'Casual Leave': 2,
                          'Sick Leave': 1,
                          'Earned Leave': 3,
                          'Unpaid Leave': 0,
                        };
                        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
                          usedCounts['Casual Leave'] = 0;
                          usedCounts['Sick Leave'] = 0;
                          usedCounts['Earned Leave'] = 0;
                          usedCounts['Unpaid Leave'] = 0;
                          for (var doc in snapshot.data!.docs) {
                            final data = doc.data();
                            final type = data['leaveType'] as String? ?? '';
                            final count = (data['numberOfDays'] ?? data['days'] ?? 1) as int;
                            if (usedCounts.containsKey(type)) {
                              usedCounts[type] = (usedCounts[type] ?? 0) + count;
                            }
                          }
                        }
                        return Expanded(
                          child: Row(
                            children: [
                              _balanceCard(
                                context,
                                'Casual Leave',
                                totalAllowances['Casual Leave']!,
                                usedCounts['Casual Leave']!,
                                AppColors.primary,
                                isDark,
                              ),
                              const SizedBox(width: 16),
                              _balanceCard(
                                context,
                                'Sick Leave',
                                totalAllowances['Sick Leave']!,
                                usedCounts['Sick Leave']!,
                                AppColors.error,
                                isDark,
                              ),
                              const SizedBox(width: 16),
                              _balanceCard(
                                context,
                                'Earned Leave',
                                totalAllowances['Earned Leave']!,
                                usedCounts['Earned Leave']!,
                                AppColors.success,
                                isDark,
                              ),
                              const SizedBox(width: 16),
                              _balanceCard(
                                context,
                                'Unpaid Leave',
                                totalAllowances['Unpaid Leave']!,
                                usedCounts['Unpaid Leave']!,
                                Colors.grey,
                                isDark,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Apply Form
                Expanded(
                  child: FadeSlideTransition(
                    delay: const Duration(milliseconds: 200),
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: GlassStyles.containerDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "Apply for Leave",
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            "Leave Type",
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedLeaveType,
                            decoration: InputDecoration(
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            ),
                            items: _leaveTypes
                                .map(
                                  (t) => DropdownMenuItem(
                                    value: t,
                                    child: Text(t),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedLeaveType = v!),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: _datePicker(
                                  context,
                                  'From Date',
                                  _fromDate,
                                  isDark,
                                  (d) => setState(() => _fromDate = d),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _datePicker(
                                  context,
                                  'To Date',
                                  _toDate,
                                  isDark,
                                  (d) => setState(() => _toDate = d),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Text(
                            "Reason",
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _reasonCtrl,
                            maxLines: 4,
                            decoration: InputDecoration(
                              hintText: "Describe the reason for your leave...",
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              contentPadding: const EdgeInsets.all(16),
                            ),
                          ),
                          const SizedBox(height: 28),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ? null : _submitLeave,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(LucideIcons.send, size: 18),
                                        SizedBox(width: 8),
                                        Text(
                                          "Submit Application",
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                // Leave History
                Expanded(
                  child: FadeSlideTransition(
                    delay: const Duration(milliseconds: 300),
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: GlassStyles.containerDecoration(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "Leave History",
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                          ),
                          const SizedBox(height: 20),
                          StreamBuilder<QuerySnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('leave_requests')
                                .where(
                                  'employeeId',
                                  isEqualTo: ref
                                          .watch(currentUserProvider)
                                          .value
                                          ?.uid ??
                                      'EMP001',
                                )
                                .snapshots(),
                            builder: (context, snapshot) {
                              if (snapshot.hasError) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: Text("Error loading leave history"),
                                  ),
                                );
                              }
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              }

                              final docs = snapshot.data?.docs.toList() ?? [];
                              docs.sort((a, b) {
                                final aData = a.data();
                                final bData = b.data();
                                final aTime = aData['createdAt'] as Timestamp?;
                                final bTime = bData['createdAt'] as Timestamp?;
                                if (aTime == null && bTime == null) return 0;
                                if (aTime == null) return 1;
                                if (bTime == null) return -1;
                                return bTime.compareTo(aTime);
                              });

                              if (docs.isEmpty) {
                                return const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32),
                                  child: Center(
                                    child: Text("No leave history found"),
                                  ),
                                );
                              }

                              return SizedBox(
                                height: 420, // Approx height for 4 cards
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: docs.length,
                                  itemBuilder: (context, index) {
                                    final data = docs[index].data();
                                    return _historyItemFromData(
                                      context,
                                      data,
                                      isDark,
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _balanceCard(
    BuildContext context,
    String type,
    int total,
    int balance,
    Color color,
    bool isDark,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: GlassStyles.containerDecoration(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(LucideIcons.calendarDays, color: color, size: 20),
            ),
            const SizedBox(height: 12),
            Text(
              type,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "$balance",
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              "of $total days",
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _datePicker(
    BuildContext context,
    String label,
    DateTime? date,
    bool isDark,
    ValueChanged<DateTime> onPick,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDark ? Colors.white70 : Colors.black87,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? now,
              firstDate: now.subtract(const Duration(days: 30)),
              lastDate: now.add(const Duration(days: 365)),
            );
            if (picked != null) onPick(picked);
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.03),
              border: Border.all(
                color: isDark ? Colors.white24 : Colors.black26,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  LucideIcons.calendarDays,
                  size: 16,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    date != null
                        ? "${date.day}/${date.month}/${date.year}"
                        : "Select date",
                    style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _historyItemFromData(
    BuildContext context,
    Map<String, dynamic> data,
    bool isDark,
  ) {
    final status = data['status'] ?? 'Pending';
    Color statusColor;
    if (status == 'Approved') {
      statusColor = AppColors.success;
    } else if (status == 'Rejected') {
      statusColor = AppColors.error;
    } else {
      statusColor = Colors.orange;
    }

    DateTime? fromDate;
    if (data['fromDate'] is Timestamp) {
      fromDate = (data['fromDate'] as Timestamp).toDate();
    } else if (data['fromDate'] is String) {
      fromDate = DateTime.tryParse(data['fromDate']);
    } else if (data['startDate'] is Timestamp) {
      fromDate = (data['startDate'] as Timestamp).toDate();
    } else if (data['startDate'] is String) {
      fromDate = DateTime.tryParse(data['startDate']);
    }

    DateTime? toDate;
    if (data['toDate'] is Timestamp) {
      toDate = (data['toDate'] as Timestamp).toDate();
    } else if (data['toDate'] is String) {
      toDate = DateTime.tryParse(data['toDate']);
    } else if (data['endDate'] is Timestamp) {
      toDate = (data['endDate'] as Timestamp).toDate();
    } else if (data['endDate'] is String) {
      toDate = DateTime.tryParse(data['endDate']);
    }

    final fromStr = fromDate != null ? DateFormat('dd MMM').format(fromDate) : '';
    final toStr = toDate != null ? DateFormat('dd MMM').format(toDate) : '';
    final int days = (data['numberOfDays'] ?? data['days'] ?? (fromDate != null && toDate != null ? toDate.difference(fromDate).inDays + 1 : 1)) as int;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.black.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                data['leaveType'] ?? 'Leave',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: isDark ? Colors.white : AppColors.textPrimaryLight,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                LucideIcons.calendarRange,
                size: 13,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              const SizedBox(width: 6),
              Text(
                "$fromStr – $toStr  ($days day${days > 1 ? 's' : ''})",
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            "Reason: ${data['reason'] ?? ''}",
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }

  void _submitLeave() async {
    if (_fromDate == null ||
        _toDate == null ||
        _reasonCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please fill all fields"),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    setState(() => _isSubmitting = true);

    final currentUserAsync = ref.read(currentUserProvider);
    final user = currentUserAsync.value;
    if (user == null) {
      setState(() => _isSubmitting = false);
      return;
    }

    try {
      final docRef = FirebaseFirestore.instance
          .collection('leave_requests')
          .doc();
      await docRef.set({
        'leaveId': docRef.id,
        'employeeId': user.uid,
        'employeeName': user.name,
        'leaveType': _selectedLeaveType,
        'fromDate': Timestamp.fromDate(_fromDate!),
        'toDate': Timestamp.fromDate(_toDate!),
        'reason': _reasonCtrl.text.trim(),
        'status': 'Pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final notifRef = FirebaseFirestore.instance
          .collection('notifications')
          .doc();
      await notifRef.set({
        'notificationId': notifRef.id,
        'type': 'leave',
        'title': 'New Leave Request',
        'message': '${user.name} applied for $_selectedLeaveType',
        'employeeId': user.uid,
        'employeeName': user.name,
        'leaveId': docRef.id,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("✅ Leave application submitted successfully!"),
            backgroundColor: Colors.green,
          ),
        );
        _reasonCtrl.clear();
        setState(() {
          _fromDate = null;
          _toDate = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }
}
