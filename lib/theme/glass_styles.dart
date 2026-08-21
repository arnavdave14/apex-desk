import 'package:flutter/material.dart';
import 'dart:ui';
import 'app_colors.dart';

class GlassStyles {
  /// Returns a decoration with a frosted glass effect and subtle border.
  static BoxDecoration containerDecoration(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BoxDecoration(
      color: isDark
          ? AppColors.glassBackgroundDark
          : AppColors.glassBackgroundLight,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: isDark ? AppColors.glassBorderDark : AppColors.glassBorderLight,
        width: 1.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }

  /// A widget wrapper that applies a blur backdrop filter.
  static Widget blurWrapper({
    required Widget child,
    double sigma = 10.0,
    BorderRadius? borderRadius,
  }) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: child,
      ),
    );
  }
}
