import 'package:flutter/material.dart';
import '../../animations/hover_scale_wrapper.dart';

enum PremiumButtonStyle { primary, secondary, danger, outline }

class PremiumButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final PremiumButtonStyle style;
  final IconData? icon;
  final bool isLoading;
  final bool isExpanded;

  const PremiumButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.style = PremiumButtonStyle.primary,
    this.icon,
    this.isLoading = false,
    this.isExpanded = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isDisabled = onPressed == null || isLoading;

    Color backgroundColor;
    Color foregroundColor;
    BorderSide? border;

    switch (style) {
      case PremiumButtonStyle.primary:
        backgroundColor = const Color(0xFF6366F1);
        foregroundColor = Colors.white;
        break;
      case PremiumButtonStyle.secondary:
        backgroundColor = isDark ? Colors.white12 : Colors.black12;
        foregroundColor = isDark ? Colors.white : Colors.black87;
        break;
      case PremiumButtonStyle.danger:
        backgroundColor = const Color(0xFFEF4444);
        foregroundColor = Colors.white;
        break;
      case PremiumButtonStyle.outline:
        backgroundColor = Colors.transparent;
        foregroundColor = isDark ? Colors.white : Colors.black87;
        border = BorderSide(color: isDark ? Colors.white24 : Colors.black26);
        break;
    }

    if (isDisabled) {
      backgroundColor = isDark ? Colors.white10 : Colors.black12;
      foregroundColor = isDark ? Colors.white38 : Colors.black38;
      border = null;
    }

    Widget buttonContent = Row(
      mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: foregroundColor,
            ),
          )
        else if (icon != null) ...[
          Icon(icon, size: 18, color: foregroundColor),
          const SizedBox(width: 8),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: foregroundColor,
            letterSpacing: 0.3,
          ),
        ),
      ],
    );

    Widget button = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: 44,
      width: isExpanded ? double.infinity : null,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        border: border != null ? Border.fromBorderSide(border) : null,
        boxShadow: (style == PremiumButtonStyle.primary && !isDisabled)
            ? [
                BoxShadow(
                  color: backgroundColor.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                )
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isDisabled ? null : onPressed,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: isExpanded ? 0 : 24),
            child: buttonContent,
          ),
        ),
      ),
    );

    return isDisabled
        ? button
        : HoverScaleWrapper(
            scale: 1.02,
            child: button,
          );
  }
}
