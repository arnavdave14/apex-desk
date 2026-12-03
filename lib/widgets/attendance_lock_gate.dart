import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/attendance_provider.dart';
import '../providers/auth_provider.dart';
import '../utils/app_router.dart';

/// Full-screen gate shown on Windows when an employee is logged in but has
/// not yet punched Time In for the current session.
class AttendanceLockGate extends ConsumerStatefulWidget {
  const AttendanceLockGate({super.key});

  @override
  ConsumerState<AttendanceLockGate> createState() => _AttendanceLockGateState();
}

class _AttendanceLockGateState extends ConsumerState<AttendanceLockGate> {
  String _workMode = 'OFFICE';
  bool _submitting = false;
  String? _errorText;

  Future<void> _handleTimeIn() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final error = await ref.read(attendanceProvider.notifier).clockIn(_workMode);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _errorText = error;
    });
  }

  Future<void> _handleSignOut() async {
    await ref.read(currentUserProvider.notifier).logout();
    if (!mounted) return;
    ref.read(appRouterProvider).go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).value;
    final attendance = ref.watch(attendanceProvider);
    final isLoading = attendance.isLoading && attendance.dashboardData == null;
    final theme = Theme.of(context);
    final nowStr = DateFormat('EEEE, MMM d • hh:mm a').format(DateTime.now());

    return Material(
      color: theme.colorScheme.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.fingerprint_rounded,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Time In Required',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    user != null
                        ? 'Welcome, ${user.name}. Please record your Time In to unlock your workstation.'
                        : 'Please record your Time In to continue.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    nowStr,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (isLoading) ...[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 12),
                    const Text('Checking attendance status...'),
                  ] else ...[
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(
                          value: 'OFFICE',
                          label: Text('Office'),
                          icon: Icon(Icons.apartment_rounded),
                        ),
                        ButtonSegment(
                          value: 'REMOTE',
                          label: Text('Remote'),
                          icon: Icon(Icons.home_work_rounded),
                        ),
                      ],
                      selected: {_workMode},
                      onSelectionChanged: _submitting
                          ? null
                          : (val) => setState(() => _workMode = val.first),
                    ),
                    const SizedBox(height: 20),
                    if (_errorText != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.red.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          _errorText!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.red.shade700),
                        ),
                      ),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _submitting ? null : _handleTimeIn,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.login_rounded),
                        label: Text(
                          _submitting ? 'Recording Time In...' : 'Time In to Unlock',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _submitting ? null : _handleSignOut,
                      icon: const Icon(Icons.switch_account_rounded, size: 18),
                      label: const Text('Switch Account / Sign Out'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
