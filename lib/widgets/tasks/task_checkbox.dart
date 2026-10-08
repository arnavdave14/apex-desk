import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Polished, animated task status checkbox for ApexDesk.
///
/// Features:
/// - 22x22 visual box with rounded corners (~6.5px) and crisp border.
/// - 44x44 accessible interaction target for desktop/touch usability.
/// - Smooth stroke-drawing checkmark animation recreating SVG stroke-dash behavior natively.
/// - Subtle hover scale (1.05x) and border highlight.
/// - Corporate SaaS color styling (Emerald checked, neutral unchecked).
/// - Keyboard Space/Enter activation, semantic screen reader announcements.
class TaskCheckbox extends StatefulWidget {
  final bool isCompleted;
  final VoidCallback? onToggle;
  final bool isDark;
  final String? semanticLabel;
  final Alignment alignment;

  const TaskCheckbox({
    super.key,
    required this.isCompleted,
    this.onToggle,
    required this.isDark,
    this.semanticLabel,
    this.alignment = Alignment.center,
  });

  @override
  State<TaskCheckbox> createState() => _TaskCheckboxState();
}

class _TaskCheckboxState extends State<TaskCheckbox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _checkAnimation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: widget.isCompleted ? 1.0 : 0.0,
    );
    _checkAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
  }

  @override
  void didUpdateWidget(TaskCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCompleted != oldWidget.isCompleted) {
      if (widget.isCompleted) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInteractive = widget.onToggle != null;
    final isCompleted = widget.isCompleted;
    final isDark = widget.isDark;
    final label = widget.semanticLabel ??
        (isCompleted ? 'Task completed' : 'Task incomplete');

    const completedBg = Color(0xFF10B981); // Emerald
    final idleBg = isDark
        ? Colors.white.withValues(alpha: 0.03)
        : const Color(0xFFF8FAFC);

    final idleBorder = isDark ? Colors.white24 : const Color(0xFFCBD5E1);
    final hoverBorder = isDark ? Colors.white60 : const Color(0xFF94A3B8);

    return Semantics(
      label: label,
      checked: isCompleted,
      button: isInteractive,
      enabled: isInteractive,
      child: FocusableActionDetector(
        mouseCursor: isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
        shortcuts: isInteractive
            ? const {
                SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
                SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              }
            : const {},
        actions: isInteractive
            ? {
                ActivateIntent: CallbackAction<ActivateIntent>(
                  onInvoke: (_) {
                    widget.onToggle?.call();
                    return null;
                  },
                ),
              }
            : const {},
        child: MouseRegion(
          opaque: false,
          onEnter: (_) {
            if (isInteractive && mounted && !_isHovered) {
              setState(() => _isHovered = true);
            }
          },
          onExit: (_) {
            if (mounted && _isHovered) {
              setState(() => _isHovered = false);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggle ?? () {},
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 44,
                minHeight: 44,
              ),
              child: Align(
                alignment: widget.alignment,
                child: Padding(
                  padding: widget.alignment == Alignment.topCenter
                      ? const EdgeInsets.only(top: 1)
                      : EdgeInsets.zero,
                  child: AnimatedScale(
                  scale: _isHovered && isInteractive ? 1.05 : 1.0,
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.easeOutCubic,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isCompleted ? completedBg : idleBg,
                      borderRadius: BorderRadius.circular(6.5),
                      border: Border.all(
                        color: isCompleted
                            ? completedBg
                            : (_isHovered && isInteractive ? hoverBorder : idleBorder),
                        width: isCompleted ? 1.6 : 1.5,
                      ),
                      boxShadow: isCompleted
                          ? [
                              BoxShadow(
                                color: completedBg.withValues(alpha: 0.3),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: AnimatedBuilder(
                      animation: _checkAnimation,
                      builder: (context, _) {
                        return CustomPaint(
                          size: const Size(22, 22),
                          painter: _CheckmarkPainter(
                            progress: _checkAnimation.value,
                            color: Colors.white,
                            strokeWidth: 2.0,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  }
}

/// Custom painter that draws an animated checkmark stroke using path metrics.
class _CheckmarkPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  _CheckmarkPainter({
    required this.progress,
    required this.color,
    this.strokeWidth = 2.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0) return;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    // Proportional coordinates within 22x22 box
    path.moveTo(size.width * 0.27, size.height * 0.52);
    path.lineTo(size.width * 0.44, size.height * 0.71);
    path.lineTo(size.width * 0.76, size.height * 0.33);

    final metrics = path.computeMetrics().toList();
    for (final metric in metrics) {
      final extractLength = metric.length * progress;
      final animatedPath = metric.extractPath(0.0, extractLength);
      canvas.drawPath(animatedPath, paint);
    }
  }

  @override
  bool shouldRepaint(_CheckmarkPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
