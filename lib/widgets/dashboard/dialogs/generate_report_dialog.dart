import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/widgets/common/custom_overlay_dropdown.dart';
import '../../../providers/activity_log_provider.dart';

Future<void> showGenerateReportDialog(BuildContext context) async {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (context, animation, secondaryAnimation) {
      return const _GenerateReportDialogContent();
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curvedAnimation = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curvedAnimation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.95, end: 1.0).animate(curvedAnimation),
          child: child,
        ),
      );
    },
  );
}

class _GenerateReportDialogContent extends ConsumerStatefulWidget {
  const _GenerateReportDialogContent();

  @override
  ConsumerState<_GenerateReportDialogContent> createState() =>
      _GenerateReportDialogContentState();
}

class _GenerateReportDialogContentState
    extends ConsumerState<_GenerateReportDialogContent> {
  String _reportType = 'Financial Summary';
  bool _isSaving = false;

  void _generate() async {
    setState(() => _isSaving = true);

    // Simulate generation delay
    await Future.delayed(const Duration(milliseconds: 800));

    // Add Activity Log
    await ref
        .read(activityLogProvider.notifier)
        .addLog(
          module: 'Report',
          description: 'Generated $_reportType report.',
          performedBy: 'Admin',
        );

    if (mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$_reportType generated successfully.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 400,
        padding: const EdgeInsets.all(24),
        child: FocusableActionDetector(
          autofocus: true,
          shortcuts: {
            LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.enter):
                const ActivateIntent(),
            LogicalKeySet(LogicalKeyboardKey.enter): const ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (intent) {
                _generate();
                return null;
              },
            ),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Generate Report',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              CustomOverlayDropdown<String>(
                label: 'Report Type',
                value: _reportType,
                items: const [
                  'Financial Summary',
                  'Employee Attendance',
                  'Project Progress',
                  'Lead Conversion',
                ],
                itemLabel: (r) => r,
                isDark: Theme.of(context).brightness == Brightness.dark,
                onChanged: (val) {
                  setState(() => _reportType = val);
                },
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white70 : const Color(0xFF475569),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: _isSaving ? null : _generate,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
                      side: BorderSide(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        width: 1.0,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: _isSaving
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          )
                        : const Text(
                            'Generate',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
