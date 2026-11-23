import 'dart:ui';
import 'package:flutter/material.dart';

class PremiumContentCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;

  const PremiumContentCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedRadius = borderRadius ?? BorderRadius.circular(22);

    final glassFill = isDark
        ? const Color(0xFF10172A).withValues(alpha: 0.78)
        : Colors.white.withValues(alpha: 0.82);

    final border = Border.all(
      color: isDark
          ? Colors.white.withValues(alpha: 0.12)
          : const Color(0xFFCBD5E1).withValues(alpha: 0.65),
      width: 1.2,
    );

    final shadows = [
      BoxShadow(
        color: (isDark ? Colors.black : const Color(0xFF64748B))
            .withValues(alpha: isDark ? 0.35 : 0.08),
        blurRadius: 24,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: (isDark ? const Color(0xFF6366F1) : const Color(0xFF3B82F6))
            .withValues(alpha: isDark ? 0.06 : 0.03),
        blurRadius: 40,
        offset: const Offset(0, 16),
      ),
    ];

    return ClipRRect(
      borderRadius: resolvedRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: glassFill,
            borderRadius: resolvedRadius,
            border: border,
            boxShadow: shadows,
          ),
          child: child,
        ),
      ),
    );
  }
}

class PremiumCardHeader extends StatelessWidget {
  final Widget icon;
  final String title;
  final Color iconBackgroundColor;
  final Widget? trailing;

  const PremiumCardHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.iconBackgroundColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: iconBackgroundColor.withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: iconBackgroundColor.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: icon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}
