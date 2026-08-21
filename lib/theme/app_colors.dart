import 'package:flutter/material.dart';

class AppColors {
  // Primary & Accent Colors (Premium Corporate Look)
  static const Color primary = Color(0xFF4F46E5); // Deep Indigo
  static const Color primaryDark = Color(0xFF3730A3);
  static const Color primaryLight = Color(0xFF818CF8);

  static const Color secondary = Color(0xFF0EA5E9); // Ocean Blue
  static const Color accent = Color(0xFF8B5CF6); // Purple

  static const Color success = Color(0xFF10B981); // Emerald Green
  static const Color warning = Color(0xFFF59E0B); // Amber
  static const Color error = Color(0xFFEF4444); // Red
  static const Color info = Color(0xFF3B82F6); // Blue

  // Background Colors (Light Theme)
  static const Color backgroundLight = Color(0xFFF4F7FE); // Very soft blue-grey
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFFFFFFF);

  // Background Colors (Dark Theme)
  static const Color backgroundDark = Color(0xFF0B0F19); // Deep dark blue/black
  static const Color surfaceDark = Color(0xFF131B2F);
  static const Color cardDark = Color(0xFF1E293B);

  // Text Colors
  static const Color textPrimaryLight = Color(0xFF1E293B); // Slate 800
  static const Color textSecondaryLight = Color(0xFF64748B); // Slate 500
  static const Color textPrimaryDark = Color(0xFFF8FAFC); // Slate 50
  static const Color textSecondaryDark = Color(0xFF94A3B8); // Slate 400

  // Glassmorphism properties
  static const Color glassBorderLight = Color(0x33FFFFFF);
  static const Color glassBorderDark = Color(0x33000000);
  static const Color glassBackgroundLight = Color(0xB3FFFFFF);
  static const Color glassBackgroundDark = Color(0xB31E293B);

  // Premium Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF4F46E5), Color(0xFF8B5CF6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient successGradient = LinearGradient(
    colors: [Color(0xFF10B981), Color(0xFF34D399)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
