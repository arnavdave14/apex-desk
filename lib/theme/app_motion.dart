import 'package:flutter/material.dart';

/// Centralized Motion Design Tokens & Utilities for ApexDesk Enterprise UI.
///
/// Follows rigorous interaction standards:
/// - Hover/Interaction: 180–220ms
/// - Small Transitions: 250–350ms
/// - Page & Section Entrances: 300–450ms
/// - Progress Indicators / Metrics: 500–800ms
/// - Consistent Curves: [Curves.easeOutCubic] for deceleration, [Curves.easeInOutCubic] for bi-directional transitions.
class AppMotion {
  // ── Standard Durations ──────────────────────────────────────────────────────
  static const Duration hover = Duration(milliseconds: 200);
  static const Duration press = Duration(milliseconds: 120);
  static const Duration quick = Duration(milliseconds: 250);
  static const Duration entrance = Duration(milliseconds: 380);
  static const Duration progress = Duration(milliseconds: 650);

  // ── Standard Curves ─────────────────────────────────────────────────────────
  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve easeInOut = Curves.easeInOutCubic;

  // ── Stagger Constants ───────────────────────────────────────────────────────
  static const int staggerStepMs = 50;

  // ── Scale Constants (Strictly <= 1.02) ──────────────────────────────────────
  static const double cardHoverScale = 1.01;
  static const double buttonPressScale = 0.985;
}

/// Lightweight, performant section entrance animation.
///
/// Performs a single fade-in + subtle 10px vertical slide on mount with
/// optional stagger delay based on section index. Avoids allocating
/// persistent controllers or rebuilding continuously.
class StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration duration;
  final Duration? delay;
  final double verticalOffset;

  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.duration = AppMotion.entrance,
    this.delay,
    this.verticalOffset = 10.0,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.easeOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: Offset(0, widget.verticalOffset / 300.0),
      end: Offset.zero,
    ).animate(_fadeAnimation);

    final delay = widget.delay ??
        Duration(milliseconds: widget.index * AppMotion.staggerStepMs);

    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      Future.delayed(delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}

/// One-time count-up animation for numeric KPI values on load.
///
/// Transitions from 0 to the target integer over [duration] using [AppMotion.easeOut].
class AnimatedCountText extends StatelessWidget {
  final int targetValue;
  final TextStyle? style;
  final Duration duration;
  final int padLeft;

  const AnimatedCountText({
    super.key,
    required this.targetValue,
    this.style,
    this.duration = AppMotion.progress,
    this.padLeft = 2,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: targetValue.toDouble()),
      duration: duration,
      curve: AppMotion.easeOut,
      builder: (context, val, _) {
        final formatted =
            val.toInt().toString().padLeft(padLeft, '0');
        return Text(
          formatted,
          style: style,
        );
      },
    );
  }
}
