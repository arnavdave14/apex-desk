import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// ChatGPT-style minimalist sidebar toggle button using the panel-left icon.
class SidebarToggleButton extends StatefulWidget {
  final bool isCollapsed;
  final bool isDark;
  final VoidCallback onToggle;
  final double size;

  const SidebarToggleButton({
    super.key,
    required this.isCollapsed,
    required this.isDark,
    required this.onToggle,
    this.size = 34.0,
  });

  @override
  State<SidebarToggleButton> createState() => _SidebarToggleButtonState();
}

class _SidebarToggleButtonState extends State<SidebarToggleButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final iconColor = _isHovered
        ? (widget.isDark ? Colors.white : const Color(0xFF0F172A))
        : (widget.isDark ? Colors.white70 : const Color(0xFF64748B));

    return Tooltip(
      message: widget.isCollapsed
          ? 'Open sidebar (Ctrl + B)'
          : 'Close sidebar (Ctrl + B)',
      waitDuration: const Duration(milliseconds: 350),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onToggle,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOut,
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: _isHovered ? hoverBg : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(
              LucideIcons.panelLeft,
              size: 18,
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}

