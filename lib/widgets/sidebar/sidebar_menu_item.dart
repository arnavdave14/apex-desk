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
    // Defer the layout-affecting setState to avoid re-entrant hits on
    // MouseTracker when this fires during a route-transition device-update.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _isHovered = true);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _hoverCtrl.forward(); });
  }

  void _onExit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _isHovered = false);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _hoverCtrl.reverse(); });
  }

  @override
  Widget build(BuildContext context) {
    final textColor =
        widget.titleColor ??
        (widget.isLightMode
            ? (widget.isActive
                ? const Color(0xFF0F172A)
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
                ? widget.accent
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
              height: 38,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: null,
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.hardEdge,
                child: InkWell(
                  onTap: widget.onTap,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  splashFactory: NoSplash.splashFactory,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisAlignment: widget.isCollapsed
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        AnimatedScale(
                          scale: _isHovered ? 1.05 : 1.00,
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(widget.icon, size: 20, color: iconColor),
                              if (widget.isCollapsed &&
                                  widget.badgeCount != null &&
                                  widget.badgeCount! > 0)
                                Positioned(
                                  top: -2,
                                  right: -2,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFEF4444),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!widget.isCollapsed)
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                if (constraints.maxWidth < 40) {
                                  return const SizedBox.shrink();
                                }
                                return ClipRect(
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 14),
                                    child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: AnimatedDefaultTextStyle(
                                            duration: const Duration(milliseconds: 160),
                                            curve: Curves.easeOutCubic,
                                            style: TextStyle(
                                              fontSize: 14,
                                              height: 1.05,
                                              fontWeight: FontWeight.w500,
                                              color: textColor,
                                            ),
                                            child: Text(
                                              widget.title,
                                              overflow: TextOverflow.ellipsis,
                                              maxLines: 1,
                                            ),
                                          ),
                                        ),
                                        if (widget.badgeCount != null &&
                                            widget.badgeCount! > 0) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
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
                                    const SizedBox(height: 0),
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
                                                width: widget.isActive
                                                    ? 64.0
                                                    : _lineAnim.value * 64.0,
                                                decoration: BoxDecoration(
                                                  color: widget.titleColor ?? widget.accent,
                                                  borderRadius: BorderRadius.circular(1),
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
                    ],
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
