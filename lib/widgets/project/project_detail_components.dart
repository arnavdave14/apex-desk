import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_colors.dart';

// ─── Reusable Underline Tab Item with Counter Badge --------------
class UnderlineTabItem extends StatefulWidget {
  final int index;
  final String label;
  final IconData icon;
  final int? count;
  final bool isActive;
  final bool isDark;
  final VoidCallback onTap;

  const UnderlineTabItem({
    super.key,
    required this.index,
    required this.label,
    required this.icon,
    this.count,
    required this.isActive,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<UnderlineTabItem> createState() => _UnderlineTabItemState();
}

class _UnderlineTabItemState extends State<UnderlineTabItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppColors.primary;
    final isDark = widget.isDark;

    // Item color for icon & text
    final Color itemColor;
    if (widget.isActive) {
      itemColor = activeColor;
    } else if (_isHovered) {
      itemColor = isDark ? const Color(0xFF60A5FA) : activeColor;
    } else {
      itemColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    }

    final countBgColor = widget.isActive
        ? activeColor.withValues(alpha: isDark ? 0.25 : 0.12)
        : (_isHovered
            ? activeColor.withValues(alpha: isDark ? 0.18 : 0.08)
            : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)));

    final countTextColor = (widget.isActive || _isHovered)
        ? activeColor
        : (isDark ? Colors.white70 : const Color(0xFF64748B));

    // Circular / rounded box background and border
    final Color boxBgColor;
    final Border boxBorder;
    if (widget.isActive) {
      boxBgColor = activeColor.withValues(alpha: isDark ? 0.16 : 0.09);
      boxBorder = Border.all(
        color: activeColor.withValues(alpha: isDark ? 0.35 : 0.22),
        width: 1.0,
      );
    } else if (_isHovered) {
      boxBgColor = activeColor.withValues(alpha: isDark ? 0.12 : 0.06);
      boxBorder = Border.all(
        color: activeColor.withValues(alpha: isDark ? 0.25 : 0.15),
        width: 1.0,
      );
    } else {
      boxBgColor = Colors.transparent;
      boxBorder = Border.all(color: Colors.transparent, width: 1.0);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: const EdgeInsets.only(right: 6),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // ── Circular / Rounded Box Capsule on Hover & Active ──
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOutCubic,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                decoration: BoxDecoration(
                  color: boxBgColor,
                  borderRadius: BorderRadius.circular(24),
                  border: boxBorder,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.icon,
                      size: 15,
                      color: itemColor,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: (widget.isActive || _isHovered)
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: widget.isActive
                            ? (isDark ? Colors.white : const Color(0xFF0F172A))
                            : itemColor,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (widget.count != null) ...[
                      const SizedBox(width: 7),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: countBgColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${widget.count}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: (widget.isActive || _isHovered)
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: countTextColor,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // ── Animated Blue Underline on Hover & Active ──
              Positioned(
                bottom: 0,
                left: 14,
                right: 14,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 380),
                  curve: Curves.easeInOutCubic,
                  tween: Tween<double>(
                    begin: 0.0,
                    end: (widget.isActive || _isHovered) ? 1.0 : 0.0,
                  ),
                  builder: (context, factor, _) {
                    return Align(
                      alignment: Alignment.center,
                      child: FractionallySizedBox(
                        widthFactor: factor,
                        child: Container(
                          height: 2.8,
                          decoration: BoxDecoration(
                            color: widget.isActive
                                ? activeColor
                                : activeColor.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(2),
                          ),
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
    );
  }
}

// ─── Fluid Sliding Scope Switcher (macOS / iOS Segmented Control) ───
class SlidingScopeSelector extends StatelessWidget {
  final bool isOnlyMyTasks;
  final int allTasksCount;
  final int myTasksCount;
  final bool isDark;
  final ValueChanged<bool> onSelectionChanged;
  final String firstLabel;
  final String secondLabel;
  final IconData firstIcon;
  final IconData secondIcon;

  static const Duration _animDuration = Duration(milliseconds: 380);
  static const Curve _animCurve = Curves.easeInOutCubic;

  const SlidingScopeSelector({
    super.key,
    required this.isOnlyMyTasks,
    required this.allTasksCount,
    required this.myTasksCount,
    required this.isDark,
    required this.onSelectionChanged,
    this.firstLabel = 'All Project Tasks',
    this.secondLabel = 'Only My Tasks',
    this.firstIcon = LucideIcons.layoutGrid,
    this.secondIcon = LucideIcons.userCheck,
  });

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft && isOnlyMyTasks) {
            onSelectionChanged(false);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowRight && !isOnlyMyTasks) {
            onSelectionChanged(true);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        height: 40,
        padding: const EdgeInsets.all(3.5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            width: 0.8,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth) / 2;
            return Stack(
              children: [
                // 1. Smooth Sliding Animated Thumb with floating depth
                AnimatedAlign(
                  alignment: isOnlyMyTasks ? Alignment.centerRight : Alignment.centerLeft,
                  duration: _animDuration,
                  curve: _animCurve,
                  child: Container(
                    width: itemWidth,
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? AppColors.primary.withValues(alpha: 0.35)
                            : const Color(0xFFCBD5E1).withValues(alpha: 0.7),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.45)
                              : Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.2)
                              : Colors.black.withValues(alpha: 0.02),
                          blurRadius: 2,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),

                // 2. Synchronized Cross-Fading Interactive Labels
                Row(
                  children: [
                    // Tab 1: First scope
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: InkWell(
                          onTap: () => onSelectionChanged(false),
                          borderRadius: BorderRadius.circular(18),
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TweenAnimationBuilder<Color?>(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  tween: ColorTween(
                                    end: !isOnlyMyTasks
                                        ? (isDark ? AppColors.primaryLight : AppColors.primary)
                                        : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                  ),
                                  builder: (context, color, child) {
                                    return Icon(
                                      firstIcon,
                                      size: 14,
                                      color: color,
                                    );
                                  },
                                ),
                                const SizedBox(width: 7),
                                AnimatedDefaultTextStyle(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: !isOnlyMyTasks ? FontWeight.w700 : FontWeight.w500,
                                    color: !isOnlyMyTasks
                                        ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                        : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                                  ),
                                  child: Text(firstLabel),
                                ),
                                const SizedBox(width: 7),
                                AnimatedContainer(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: !isOnlyMyTasks
                                        ? AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.12)
                                        : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: AnimatedDefaultTextStyle(
                                    duration: _animDuration,
                                    curve: _animCurve,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: !isOnlyMyTasks
                                          ? (isDark ? AppColors.primaryLight : AppColors.primary)
                                          : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                                    ),
                                    child: Text('$allTasksCount'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Tab 2: Second scope
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: InkWell(
                          onTap: () => onSelectionChanged(true),
                          borderRadius: BorderRadius.circular(18),
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                TweenAnimationBuilder<Color?>(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  tween: ColorTween(
                                    end: isOnlyMyTasks
                                        ? (isDark ? AppColors.primaryLight : AppColors.primary)
                                        : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                                  ),
                                  builder: (context, color, child) {
                                    return Icon(
                                      secondIcon,
                                      size: 14,
                                      color: color,
                                    );
                                  },
                                ),
                                const SizedBox(width: 7),
                                AnimatedDefaultTextStyle(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isOnlyMyTasks ? FontWeight.w700 : FontWeight.w500,
                                    color: isOnlyMyTasks
                                        ? (isDark ? Colors.white : const Color(0xFF0F172A))
                                        : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                                  ),
                                  child: Text(secondLabel),
                                ),
                                const SizedBox(width: 7),
                                AnimatedContainer(
                                  duration: _animDuration,
                                  curve: _animCurve,
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: isOnlyMyTasks
                                        ? AppColors.primary.withValues(alpha: isDark ? 0.35 : 0.12)
                                        : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: AnimatedDefaultTextStyle(
                                    duration: _animDuration,
                                    curve: _animCurve,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isOnlyMyTasks
                                          ? (isDark ? AppColors.primaryLight : AppColors.primary)
                                          : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                                    ),
                                    child: Text('$myTasksCount'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─── Interactive Hoverable Stat Card with Lift & Click ────────────
class HoverableStatCard extends StatefulWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color color;
  final IconData icon;
  final bool isDark;
  final Widget? subWidget;
  final VoidCallback? onTap;

  const HoverableStatCard({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    required this.color,
    required this.icon,
    required this.isDark,
    this.subWidget,
    this.onTap,
  });

  @override
  State<HoverableStatCard> createState() => _HoverableStatCardState();
}

class _HoverableStatCardState extends State<HoverableStatCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final canInteract = widget.onTap != null;
    final isHovered = canInteract && _isHovered;

    return Expanded(
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        cursor: canInteract
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: canInteract ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            transform:
                Matrix4.translationValues(0, isHovered ? -2.5 : 0.0, 0),
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: widget.isDark ? AppColors.cardDark : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isHovered
                    ? widget.color.withValues(
                        alpha: widget.isDark ? 0.6 : 0.45)
                    : (widget.isDark
                        ? Colors.white10
                        : const Color(0xFFE2E8F0)),
                width: isHovered ? 1.3 : 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: isHovered
                      ? widget.color.withValues(
                          alpha: widget.isDark ? 0.25 : 0.1)
                      : (widget.isDark
                          ? Colors.black.withValues(alpha: 0.2)
                          : const Color(0xFF0F172A)
                              .withValues(alpha: 0.035)),
                  blurRadius: isHovered ? 12 : 8,
                  offset: Offset(0, isHovered ? 4 : 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.max,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6.5),
                      decoration: BoxDecoration(
                        color: widget.color.withValues(
                            alpha: widget.isDark ? 0.2 : 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(widget.icon,
                          color: widget.color, size: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: widget.isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isHovered)
                      Icon(
                        LucideIcons.arrowUpRight,
                        size: 13,
                        color: widget.color,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  widget.value,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: widget.isDark
                        ? Colors.white
                        : const Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (widget.subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    widget.subtitle!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w400,
                      color: widget.isDark
                          ? Colors.white54
                          : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (widget.subWidget != null) widget.subWidget!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
