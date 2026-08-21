import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AnimatedTextButton extends StatefulWidget {
  final String text;
  final VoidCallback onTap;
  final TextStyle? style;
  final Color hoverColor;

  const AnimatedTextButton({
    super.key,
    required this.text,
    required this.onTap,
    this.style,
    this.hoverColor = const Color(0xFF6366F1),
  });

  @override
  State<AnimatedTextButton> createState() => _AnimatedTextButtonState();
}

class _AnimatedTextButtonState extends State<AnimatedTextButton>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  bool _isPressed = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final baseStyle = widget.style ?? const TextStyle(fontSize: 14);
    final color = _isHovered || _isFocused
        ? widget.hoverColor
        : (baseStyle.color ?? Colors.black87);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final hoverBgColor = isDark
        ? const Color(0xFF6366F1).withValues(alpha: 0.12)
        : Colors.indigo.shade50.withValues(alpha: 0.8);

    return FocusableActionDetector(
      onShowFocusHighlight: (hasFocus) => setState(() => _isFocused = hasFocus),
      onShowHoverHighlight: (hasHover) => setState(() => _isHovered = hasHover),
      shortcuts: {
        LogicalKeySet(LogicalKeyboardKey.enter): const ActivateIntent(),
        LogicalKeySet(LogicalKeyboardKey.space): const ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (intent) => widget.onTap(),
        ),
      },
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) {
          setState(() => _isPressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _isPressed = false),
        child: AnimatedScale(
          scale: _isPressed ? 0.97 : (_isHovered ? 1.02 : 1.0),
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: (_isHovered || _isFocused)
                  ? hoverBgColor
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: (_isHovered || _isFocused)
                    ? widget.hoverColor.withValues(alpha: 0.4)
                    : Colors.transparent,
                width: 1,
              ),
              boxShadow: _isHovered
                  ? [
                      BoxShadow(
                        color: widget.hoverColor.withValues(alpha: 0.15),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : [],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeInOut,
                  style: baseStyle.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                  child: Text(widget.text),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOutCubic,
                  height: 2,
                  width: _isHovered || _isFocused ? 28 : 0,
                  decoration: BoxDecoration(
                    color: widget.hoverColor,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
