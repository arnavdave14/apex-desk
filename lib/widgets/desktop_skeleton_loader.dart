import 'package:flutter/material.dart';

class DesktopSkeletonLoader extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;
  final EdgeInsetsGeometry? margin;

  const DesktopSkeletonLoader({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 8.0,
    this.margin,
  });

  @override
  State<DesktopSkeletonLoader> createState() => _DesktopSkeletonLoaderState();
}

class _DesktopSkeletonLoaderState extends State<DesktopSkeletonLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _animation = Tween<double>(
      begin: 0.3,
      end: 0.7,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        final baseColor = isDark
            ? const Color(0xFF1E293B)
            : Colors.grey.shade200;
        final highlightColor = isDark
            ? const Color(0xFF334155)
            : Colors.grey.shade100;

        return Container(
          width: widget.width,
          height: widget.height,
          margin: widget.margin,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              colors: [
                baseColor.withValues(alpha: _animation.value),
                highlightColor.withValues(alpha: _animation.value + 0.2),
                baseColor.withValues(alpha: _animation.value),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
        );
      },
    );
  }
}

class DesktopSkeletonList extends StatelessWidget {
  final int itemCount;
  final double itemHeight;

  const DesktopSkeletonList({
    super.key,
    this.itemCount = 4,
    this.itemHeight = 60,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        itemCount,
        (index) => DesktopSkeletonLoader(
          width: double.infinity,
          height: itemHeight,
          borderRadius: 12,
          margin: const EdgeInsets.only(bottom: 12),
        ),
      ),
    );
  }
}
