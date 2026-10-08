import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/inquiry_model.dart';
import '../../providers/inquiry_provider.dart';
import '../../theme/app_colors.dart';

class _StageItem {
  final String key;
  final String label;
  final String shortDesc;
  final IconData icon;

  const _StageItem({
    required this.key,
    required this.label,
    required this.shortDesc,
    required this.icon,
  });
}

/// Visual Sales Stage Progress Stepper
/// Displays a compact 5-milestone pipeline:
/// New ➔ Contacted ➔ Requirement ➔ Confirmed ➔ Project Created
class SalesStageStepper extends ConsumerStatefulWidget {
  final InquiryModel lead;
  final bool isAdmin;
  final VoidCallback? onConvertToProject;

  const SalesStageStepper({
    super.key,
    required this.lead,
    this.isAdmin = false,
    this.onConvertToProject,
  });

  @override
  ConsumerState<SalesStageStepper> createState() => _SalesStageStepperState();
}

class _SalesStageStepperState extends ConsumerState<SalesStageStepper> {
  bool _isUpdating = false;

  static const List<_StageItem> _stages = [
    _StageItem(
      key: 'New',
      label: 'New',
      shortDesc: 'Inquiry',
      icon: LucideIcons.sparkles,
    ),
    _StageItem(
      key: 'Contacted',
      label: 'Contacted',
      shortDesc: 'Call / Chat',
      icon: LucideIcons.phoneCall,
    ),
    _StageItem(
      key: 'Requirement',
      label: 'Requirement',
      shortDesc: 'Scope Defined',
      icon: LucideIcons.clipboardList,
    ),
    _StageItem(
      key: 'Confirmed',
      label: 'Confirmed',
      shortDesc: 'Deal Agreed',
      icon: LucideIcons.badgeCheck,
    ),
    _StageItem(
      key: 'Project Created',
      label: 'Project Created',
      shortDesc: 'In Workspace',
      icon: LucideIcons.rocket,
    ),
  ];

  int _getActiveIndex(InquiryModel lead) {
    if (lead.projectId != null && lead.projectId!.isNotEmpty) {
      return 4;
    }
    final s = lead.status.trim().toLowerCase();
    if (s == 'converted' || s == 'project created' || s == 'project') {
      return 4;
    }
    if (s == 'confirmed') return 3;
    if (s == 'requirement' || s == 'follow-up' || s == 'followup') return 2;
    if (s == 'contacted') return 1;
    if (s == 'lost') return -1;
    return 0; // Default: New
  }

  Future<void> _onStageTapped(int targetIndex) async {
    if (_isUpdating) return;
    final activeIndex = _getActiveIndex(widget.lead);

    // If already on the same stage and not project navigation
    if (targetIndex == activeIndex && targetIndex != 4) return;

    // Handle stage 4: Project Created
    if (targetIndex == 4) {
      if (widget.lead.projectId != null && widget.lead.projectId!.isNotEmpty) {
        final path = widget.isAdmin
            ? '/admin/projects/${widget.lead.projectId}'
            : '/employee/projects/${widget.lead.projectId}';
        context.go(path);
        return;
      }
      if (widget.onConvertToProject != null) {
        widget.onConvertToProject!();
        return;
      }
      _showConfirmConvertDialog();
      return;
    }

    final targetStage = _stages[targetIndex];
    await _updateStatus(targetStage.key);
  }

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _isUpdating = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(leadsProvider.notifier).updateStatus(widget.lead.id, newStatus);
      messenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 16),
              const SizedBox(width: 8),
              Text('Pipeline moved to "$newStatus"'),
            ],
          ),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to update stage: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  void _showConfirmConvertDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.rocket, color: Color(0xFF10B981), size: 20),
            ),
            const SizedBox(width: 12),
            const Text(
              'Convert Lead to Project',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to convert "${widget.lead.clientName}" into an active project? All contact details and files will be transferred to the Project Workspace.',
          style: TextStyle(
            fontSize: 13,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              final messenger = ScaffoldMessenger.of(context);
              try {
                final result = await ref
                    .read(leadsProvider.notifier)
                    .convertLeadToProject(widget.lead.id);
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Lead converted into Project successfully!'),
                    backgroundColor: AppColors.success,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                final newProjId = result['id']?.toString();
                if (newProjId != null && mounted) {
                  final path = widget.isAdmin
                      ? '/admin/projects/$newProjId'
                      : '/employee/projects/$newProjId';
                  context.go(path);
                }
              } catch (e) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Error: $e'),
                    backgroundColor: AppColors.error,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Convert Now'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeIndex = _getActiveIndex(widget.lead);
    final isLost = activeIndex == -1;

    final bgColor = isDark
        ? const Color(0xFF0F172A).withValues(alpha: 0.8)
        : const Color(0xFFF8FAFC);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ─── Header: Title & Stage Status Badge ─────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isLost
                      ? AppColors.error.withValues(alpha: 0.12)
                      : const Color(0xFF6366F1).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  isLost ? LucideIcons.alertCircle : LucideIcons.milestone,
                  size: 11,
                  color: isLost ? AppColors.error : const Color(0xFF6366F1),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Sales Pipeline Stage',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.textPrimaryLight,
                ),
              ),
              const Spacer(),
              if (isLost) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                  ),
                  child: const Text(
                    '❌ Dropped / Lost',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => _updateStatus('Contacted'),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.rotateCcw, size: 10, color: Color(0xFF3B82F6)),
                        SizedBox(width: 4),
                        Text(
                          'Reopen Lead',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF3B82F6),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: activeIndex == 4
                        ? const Color(0xFF10B981).withValues(alpha: 0.12)
                        : const Color(0xFF3B82F6).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: activeIndex == 4
                          ? const Color(0xFF10B981).withValues(alpha: 0.3)
                          : const Color(0xFF3B82F6).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: activeIndex == 4
                              ? const Color(0xFF10B981)
                              : const Color(0xFF3B82F6),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Step ${activeIndex + 1} of 5: ${_stages[activeIndex].label}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: activeIndex == 4
                              ? const Color(0xFF059669)
                              : const Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),

          // ─── 5-Milestone Stepper Nodes Row ──────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(_stages.length * 2 - 1, (index) {
              // Even indices are Stage Nodes (0, 2, 4, 6, 8)
              if (index.isEven) {
                final stageIdx = index ~/ 2;
                final stage = _stages[stageIdx];
                final isPassed = !isLost && stageIdx < activeIndex;
                final isCurrent = !isLost && stageIdx == activeIndex;
                final isFuture = isLost || stageIdx > activeIndex;

                return _buildStageNode(
                  stageIdx: stageIdx,
                  stage: stage,
                  isPassed: isPassed,
                  isCurrent: isCurrent,
                  isFuture: isFuture,
                  isDark: isDark,
                );
              }

              // Odd indices are Connecting Lines (1, 3, 5, 7)
              final leftStageIdx = (index - 1) ~/ 2;
              final isLineCompleted = !isLost && leftStageIdx < activeIndex;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: isLineCompleted
                          ? const Color(0xFF10B981)
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : const Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildStageNode({
    required int stageIdx,
    required _StageItem stage,
    required bool isPassed,
    required bool isCurrent,
    required bool isFuture,
    required bool isDark,
  }) {
    Color circleColor;
    Color iconColor;
    Widget innerContent;

    if (isPassed) {
      circleColor = const Color(0xFF10B981);
      iconColor = Colors.white;
      innerContent = const Icon(LucideIcons.check, size: 13, color: Colors.white);
    } else if (isCurrent) {
      circleColor = const Color(0xFF3B82F6);
      iconColor = Colors.white;
      innerContent = Icon(stage.icon, size: 12.5, color: Colors.white);
    } else {
      circleColor = isDark
          ? const Color(0xFF1E293B)
          : const Color(0xFFF1F5F9);
      iconColor = isDark
          ? Colors.white.withValues(alpha: 0.35)
          : const Color(0xFF94A3B8);
      innerContent = Icon(stage.icon, size: 12, color: iconColor);
    }

    return Tooltip(
      message: 'Stage ${stageIdx + 1}: ${stage.label}\nClick to advance',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: () => _onStageTapped(stageIdx),
        borderRadius: BorderRadius.circular(8),
        hoverColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Circle Node
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 23,
                height: 23,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: circleColor,
                  border: Border.all(
                    color: isCurrent
                        ? const Color(0xFF60A5FA)
                        : (isPassed
                            ? const Color(0xFF34D399)
                            : (isDark ? Colors.white24 : const Color(0xFFCBD5E1))),
                    width: isCurrent ? 2 : 1.2,
                  ),
                  boxShadow: isCurrent
                      ? [
                          BoxShadow(
                            color: const Color(0xFF3B82F6).withValues(alpha: 0.35),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Center(child: innerContent),
              ),
              const SizedBox(height: 4),

              // Title Label
              Text(
                stage.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isCurrent
                      ? FontWeight.w700
                      : (isPassed ? FontWeight.w600 : FontWeight.w500),
                  color: isCurrent
                      ? (isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8))
                      : (isPassed
                          ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857))
                          : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
