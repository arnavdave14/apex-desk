import 'package:flutter/material.dart';
import 'sidebar_tooltip.dart';

class SidebarMenuItem extends StatefulWidget {
  final String title;
  final IconData icon;
  final bool isActive;
  final bool isCollapsed;
  final Color accent;
  final VoidCallback onTap;
  final Color? titleColor;
  final bool isLightMode;
  final int? badgeCount;

  const SidebarMenuItem({
    super.key,
    required this.title,
    required this.icon,
    required this.isActive,
    required this.isCollapsed,
    required this.accent,
    required this.onTap,
    this.titleColor,
    required this.isLightMode,
    this.badgeCount,
  });

  @override
  State<SidebarMenuItem> createState() => _SidebarMenuItemState();
}

class _SidebarMenuItemState extends State<SidebarMenuItem>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  bool _isPressed = false;
  late final AnimationController _hoverCtrl;
  late final Animation<double> _lineAnim;

  @override
  void initState() {
    super.initState();
    _hoverCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
    _lineAnim = CurvedAnimation(parent: _hoverCtrl, curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _hoverCtrl.dispose();
    super.dispose();
  }

  void _onEnter() {
    setState(() => _isHovered = true);
    _hoverCtrl.forward();
  }

  void _onExit() {
    setState(() => _isHovered = false);
    _hoverCtrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final textColor =
        widget.titleColor ??
        (widget.isLightMode
            ? (widget.isActive
                ? Colors.black
                : (_isHovered
                    ? const Color(0xFF1E293B)
                    : const Color(0xFF475569)))
            : (widget.isActive
                ? Colors.white
                : (_isHovered
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.85))));

    final iconColor =
        widget.titleColor ??
        (widget.isLightMode
            ? (widget.isActive
                ? Colors.black
                : (_isHovered ? widget.accent : const Color(0xFF64748B)))
            : (widget.isActive
                ? widget.accent
                : (_isHovered
                    ? widget.accent
                    : Colors.white.withValues(alpha: 0.70))));

    final bgColor = widget.isLightMode
        ? (_isHovered
                ? Colors.black.withValues(alpha: 0.05)
                : Colors.transparent)
        : (_isHovered
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.transparent);

    final borderColor = widget.isLightMode
        ? (_isHovered
                ? Colors.black.withValues(alpha: 0.08)
                : Colors.transparent)
        : (_isHovered
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.transparent);

    return SidebarTooltip(
      message: widget.title,
      isCollapsed: widget.isCollapsed,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => _onEnter(),
        onExit: (_) => _onExit(),
        child: Listener(
          onPointerDown: (_) {
            if (mounted) setState(() => _isPressed = true);
          },
          onPointerUp: (_) {
            if (mounted) setState(() => _isPressed = false);
          },
          onPointerCancel: (_) {
            if (mounted) setState(() => _isPressed = false);
          },
          child: AnimatedScale(
            scale: _isPressed ? 0.98 : 1.00,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              height: 44,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: null,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.hardEdge,
                child: InkWell(
                  onTap: widget.onTap,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  splashColor: widget.accent.withValues(alpha: 0.15),
                  highlightColor: widget.accent.withValues(alpha: 0.05),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
              mainAxisAlignment:
                  widget.isCollapsed
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
              children: [
                AnimatedScale(
                  scale: _isHovered ? 1.05 : 1.00,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: Icon(widget.icon, size: 20, color: iconColor),
                ),
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final double targetGap = widget.isCollapsed ? 0.0 : 14.0;
                      final double gap = constraints.maxWidth < targetGap ? constraints.maxWidth : targetGap;

                      return AnimatedOpacity(
                        opacity: widget.isCollapsed ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 150),
                        child: Padding(
                          padding: EdgeInsets.only(left: gap),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: AnimatedDefaultTextStyle(
                                      duration: const Duration(milliseconds: 160),
                                      curve: Curves.easeOutCubic,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight:
                                            widget.isActive
                                                ? FontWeight.w500
                                                : (_isHovered
                                                    ? FontWeight.w600
                                                    : FontWeight.w500),
                                        color: textColor,
                                      ),
                                      child: Text(
                                        widget.title,
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                  ),
                                  if (widget.badgeCount != null && widget.badgeCount! > 0) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        widget.badgeCount.toString(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: AnimatedBuilder(
                                      animation: _lineAnim,
                                      builder: (context, child) {
                                        if (_lineAnim.value == 0 &&
                                            !widget.isActive) {
                                          return const SizedBox.shrink();
                                        }
                                        return Container(
                                          height: 2,
                                          width:
                                              widget.isActive
                                                  ? 64.0
                                                  : _lineAnim.value * 64.0,
                                          decoration: BoxDecoration(
                                            color:
                                                widget.isActive
                                                    ? (widget.isLightMode
                                                        ? Colors.black
                                                        : widget.accent)
                                                    : (widget.titleColor ??
                                                        widget.accent),
                                            borderRadius: BorderRadius.circular(
                                              1,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: (widget.titleColor ??
                                                        widget.accent)
                                                    .withValues(alpha: 0.5),
                                                blurRadius: 4,
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ]),
            ),
          ),
        ),
      )
      ),),)
        );
  }
}
