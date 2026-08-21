import 'dart:ui';
import 'package:flutter/material.dart';

class AppGlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final BoxBorder? customBorder;
  final bool hasShadow;
  final bool isGlass;
  final Color? solidColor;

  const AppGlassContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.customBorder,
    this.hasShadow = true,
    this.isGlass = true,
    this.solidColor,
  });

  @override
  Widget build(BuildContext context) {
    // Refined values for lighter, more elegant Glass effect (Windows 11 Mica / Fluent style)
    final glassColor = Colors.black.withValues(alpha: 0.22);
    final border =
        customBorder ??
        Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1);
    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: 0.12),
      blurRadius: 24,
      offset: const Offset(0, 8),
    );

    final resolvedBorderRadius = borderRadius ?? BorderRadius.circular(32);

    if (!isGlass) {
      return Container(
        decoration: BoxDecoration(
          color:
              solidColor ??
              (Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E293B)
                  : Colors.white),
          borderRadius: resolvedBorderRadius,
          border: border,
          boxShadow: hasShadow ? [shadow] : null,
        ),
        child: child,
      );
    }

    return ClipRRect(
      borderRadius: resolvedBorderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10.5, sigmaY: 10.5),
        child: Container(
          decoration: BoxDecoration(
            color: glassColor,
            borderRadius: resolvedBorderRadius,
            border: border,
            boxShadow: hasShadow ? [shadow] : null,
          ),
          child: child,
        ),
      ),
    );
  }
}
