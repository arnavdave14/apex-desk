import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_motion.dart';
import '../dialogs/add_edit_employee_dialog.dart';
import '../dialogs/add_edit_lead_dialog.dart';
import '../dialogs/add_edit_project_dialog.dart';
import 'dialogs/generate_report_dialog.dart';

class QuickActionsSection extends StatelessWidget {
  const QuickActionsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 800;

        if (isDesktop) {
          return Row(
            children: [
              Expanded(
                child: _QuickActionButton(
                  label: 'Add Employee',
                  icon: LucideIcons.userPlus,
                  onTap: () => showAddEditEmployeeDialog(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuickActionButton(
                  label: 'Add Lead',
                  icon: LucideIcons.plusCircle,
                  onTap: () => showAddEditLeadDialog(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuickActionButton(
                  label: 'Add Project',
                  icon: LucideIcons.briefcase,
                  onTap: () => showAddEditProjectDialog(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuickActionButton(
                  label: 'Generate Report',
                  icon: LucideIcons.fileText,
                  onTap: () => showGenerateReportDialog(context),
                ),
              ),
            ],
          );
        } else {
          return Column(
            children: [
              _QuickActionButton(
                label: 'Add Employee',
                icon: LucideIcons.userPlus,
                onTap: () => showAddEditEmployeeDialog(context),
              ),
              const SizedBox(height: 16),
              _QuickActionButton(
                label: 'Add Lead',
                icon: LucideIcons.plusCircle,
                onTap: () => showAddEditLeadDialog(context),
              ),
              const SizedBox(height: 16),
              _QuickActionButton(
                label: 'Add Project',
                icon: LucideIcons.briefcase,
                onTap: () => showAddEditProjectDialog(context),
              ),
              const SizedBox(height: 16),
              _QuickActionButton(
                label: 'Generate Report',
                icon: LucideIcons.fileText,
                onTap: () => showGenerateReportDialog(context),
              ),
            ],
          );
        }
      },
    );
  }
}

class _QuickActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  State<_QuickActionButton> createState() => _QuickActionButtonState();
}

class _QuickActionButtonState extends State<_QuickActionButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).primaryColor;
    final primaryLight = primaryColor.withValues(alpha: 0.1);

    // M3 Outlined Button style interpretation
    final defaultBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final defaultBorder = isDark ? Colors.white24 : Colors.grey.shade300;
    final defaultText = isDark ? Colors.white : Colors.black87;

    final bgColor = _isHovered ? primaryLight : defaultBg;
    final borderColor = _isHovered ? primaryColor : defaultBorder;
    final iconColor = primaryColor; // Always theme colored icon

    final targetScale = _isPressed
        ? AppMotion.buttonPressScale
        : (_isHovered ? AppMotion.cardHoverScale : 1.0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_isHovered && mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (_isHovered && mounted) setState(() => _isHovered = false);
      },
      child: Listener(
        onPointerDown: (_) {
          if (mounted) setState(() => _isPressed = true);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        onPointerCancel: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        child: AnimatedScale(
          scale: targetScale,
          duration: _isPressed ? AppMotion.press : AppMotion.hover,
          curve: AppMotion.easeOut,
          child: Transform.translate(
            offset: Offset(0, _isHovered ? -2.0 : 0.0),
            child: AnimatedContainer(
              duration: AppMotion.hover,
              curve: AppMotion.easeOut,
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 1.5),
                boxShadow: [
                  if (_isHovered)
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    )
                  else
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: BorderRadius.circular(12),
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedScale(
                          scale: _isHovered ? 1.08 : 1.0,
                          duration: AppMotion.hover,
                          curve: AppMotion.easeOut,
                          child: Icon(widget.icon, size: 20, color: iconColor),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            widget.label,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: defaultText,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
