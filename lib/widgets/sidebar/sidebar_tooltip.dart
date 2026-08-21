import 'package:flutter/material.dart';

class SidebarTooltip extends StatelessWidget {
  final String message;
  final Widget child;
  final bool isCollapsed;

  const SidebarTooltip({
    super.key,
    required this.message,
    required this.child,
    required this.isCollapsed,
  });

  @override
  Widget build(BuildContext context) {
    if (!isCollapsed) {
      return child;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Tooltip(
      message: message,
      waitDuration: const Duration(milliseconds: 300),
      textStyle: TextStyle(
        color: isDark ? Colors.black87 : Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      decoration: BoxDecoration(
        color: isDark ? Colors.white : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      preferBelow: false,
      margin: const EdgeInsets.only(left: 12),
      child: child,
    );
  }
}
