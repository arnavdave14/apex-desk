import 'dart:ui';
import 'package:flutter/material.dart';

class AppGlassContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final BoxBorder? customBorder;
  final bool hasShadow;
  final bool isGlass;
  final Color? solidColor;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  const AppGlassContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.customBorder,
    this.hasShadow = true,
    this.isGlass = true,
    this.solidColor,
    this.padding,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBorderRadius = borderRadius ?? BorderRadius.circular(22);

    final glassFill = isDark
        ? const Color(0xFF0F172A).withValues(alpha: 0.72)
        : Colors.white.withValues(alpha: 0.78);

    final border = customBorder ??
        Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.85),
          width: 1.2,
        );

    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
      blurRadius: 24,
      offset: const Offset(0, 8),
      spreadRadius: 0,
    );

    if (!isGlass) {
      return Container(
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          color: solidColor ??
              (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: resolvedBorderRadius,
          border: border,
          boxShadow: hasShadow ? [shadow] : null,
        ),
        child: child,
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: resolvedBorderRadius,
        boxShadow: hasShadow ? [shadow] : null,
      ),
      child: ClipRRect(
        borderRadius: resolvedBorderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: solidColor ?? glassFill,
              borderRadius: resolvedBorderRadius,
              border: border,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

