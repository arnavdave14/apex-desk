import 'package:flutter/material.dart';

class HoverScaleWrapper extends StatefulWidget {
  final Widget child;
  final double? scale;
  final double? scaleOffset;
  final Duration duration;
  final VoidCallback? onTap;

  const HoverScaleWrapper({
    super.key,
    required this.child,
    this.scale,
    this.scaleOffset,
    this.duration = const Duration(milliseconds: 160),
    this.onTap,
  });

  @override
  State<HoverScaleWrapper> createState() => _HoverScaleWrapperState();
}

class _HoverScaleWrapperState extends State<HoverScaleWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    
    double finalScale = widget.scale ?? (1.0 + (widget.scaleOffset ?? 0.01));
    
    _animation = Tween<double>(begin: 1.0, end: finalScale).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget content = MouseRegion(
      onEnter: (_) {
        setState(() => _isHovered = true);
        _controller.forward();
      },
      onExit: (_) {
        setState(() => _isHovered = false);
        _controller.reverse();
      },
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          return Transform.scale(
            scale: _animation.value,
            child: child,
          );
        },
        child: widget.child,
      ),
    );

    if (widget.onTap != null) {
      return GestureDetector(
        onTap: widget.onTap,
        child: content,
      );
    }
    
    return content;
  }
}
