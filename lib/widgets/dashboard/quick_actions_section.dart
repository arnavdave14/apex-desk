import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'dialogs/add_employee_dialog.dart';
import 'dialogs/add_lead_dialog.dart';
import 'dialogs/add_project_dialog.dart';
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
                  onTap: () => showAddEmployeeDialog(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuickActionButton(
                  label: 'Add Lead',
                  icon: LucideIcons.plusCircle,
                  onTap: () => showAddLeadDialog(context),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _QuickActionButton(
                  label: 'Add Project',
                  icon: LucideIcons.briefcase,
                  onTap: () => showAddProjectDialog(context),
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
                onTap: () => showAddEmployeeDialog(context),
              ),
              const SizedBox(height: 16),
              _QuickActionButton(
                label: 'Add Lead',
                icon: LucideIcons.plusCircle,
                onTap: () => showAddLeadDialog(context),
              ),
              const SizedBox(height: 16),
              _QuickActionButton(
                label: 'Add Project',
                icon: LucideIcons.briefcase,
                onTap: () => showAddProjectDialog(context),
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

class _QuickActionButtonState extends State<_QuickActionButton>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  bool _isPressed = false;
  late AnimationController _iconScaleController;
  late Animation<double> _iconScaleAnimation;

  @override
  void initState() {
    super.initState();
    _iconScaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _iconScaleAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _iconScaleController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _iconScaleController.dispose();
    super.dispose();
  }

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

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _isHovered = true);
        _iconScaleController.forward();
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        _iconScaleController.reverse();
      },
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) {
          setState(() => _isPressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          height: 48,
          transform: Matrix4.translationValues(0, _isHovered ? -2.0 : 0, 0)
            * Matrix4.diagonal3Values(_isPressed ? 0.96 : 1.0, _isPressed ? 0.96 : 1.0, 1.0),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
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
              splashColor: primaryColor.withValues(alpha: 0.2),
              highlightColor: Colors.transparent, // Handled by scale
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ScaleTransition(
                      scale: _iconScaleAnimation,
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
    );
  }
}
