import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';

class CustomOverlayDropdown<T> extends StatefulWidget {
  final String label;
  final T? value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onChanged;
  final bool isDark;
  final String? hint;
  final IconData? prefixIcon;
  final Widget Function(T)? leadingBuilder;
  final bool showBorder;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final BoxDecoration? decoration;

  const CustomOverlayDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    required this.isDark,
    this.hint,
    this.prefixIcon,
    this.leadingBuilder,
    this.showBorder = true,
    this.width,
    this.height,
    this.padding,
    this.borderRadius,
    this.decoration,
  });

  @override
  State<CustomOverlayDropdown<T>> createState() =>
      _CustomOverlayDropdownState<T>();
}

class _CustomOverlayDropdownState<T> extends State<CustomOverlayDropdown<T>>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  bool _isOpen = false;
  late AnimationController _animationController;
  late Animation<double> _expandAnimation;
  final GlobalKey _dropdownKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    _removeOverlay();
    super.dispose();
  }

  void _toggleDropdown() {
    if (_isOpen) {
      _closeDropdown();
    } else {
      _openDropdown();
    }
  }

  void _openDropdown() {
    if (_overlayEntry != null) return;

    final RenderBox renderBox =
        _dropdownKey.currentContext!.findRenderObject() as RenderBox;
    final size = renderBox.size;

    _overlayEntry = _createOverlayEntry(size);
    Overlay.of(context).insert(_overlayEntry!);
    setState(() => _isOpen = true);
    _animationController.forward();
  }

  void _closeDropdown() {
    if (_overlayEntry == null) return;

    _animationController.reverse().then((_) {
      _removeOverlay();
      if (mounted) {
        setState(() => _isOpen = false);
      }
    });
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  OverlayEntry _createOverlayEntry(Size size) {
    return OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            // Background barrier to capture outside taps
            GestureDetector(
              onTap: _closeDropdown,
              behavior: HitTestBehavior.translucent,
              child: Container(
                color: Colors.transparent,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              offset: Offset(0, size.height + 6), // Dropdown appears exactly below with a tiny gap
              child: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: size.width < 140 ? 140 : size.width,
                  child: SizeTransition(
                    sizeFactor: _expandAnimation,
                    alignment: Alignment.topCenter, // Scale from top
                    child: Container(
                      constraints: const BoxConstraints(maxHeight: 280),
                      decoration: BoxDecoration(
                        color: widget.isDark
                            ? const Color(0xFF1E293B)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: widget.isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: widget.items.length,
                        separatorBuilder: (context, index) => Divider(
                          height: 1,
                          thickness: 1,
                          color: widget.isDark
                              ? Colors.white.withValues(alpha: 0.04)
                              : Colors.black.withValues(alpha: 0.04),
                        ),
                        itemBuilder: (context, index) {
                          final item = widget.items[index];
                          final isCurrent = item == widget.value;

                          return _HoverDropdownItem<T>(
                            item: item,
                            text: widget.itemLabel(item),
                            isCurrent: isCurrent,
                            isDark: widget.isDark,
                            leadingBuilder: widget.leadingBuilder,
                            onTap: () {
                              widget.onChanged(item);
                              _closeDropdown();
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayText = widget.value != null
        ? widget.itemLabel(widget.value as T)
        : (widget.hint ?? (widget.label.isNotEmpty ? 'Select ${widget.label}' : 'Select'));
    final isSelected = widget.value != null;

    final childContent = LayoutBuilder(
      builder: (context, constraints) {
        final hasBounded = constraints.hasBoundedWidth;
        final effectiveWidth =
            widget.width ?? (hasBounded ? double.infinity : 160.0);

        return CompositedTransformTarget(
          link: _layerLink,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: _dropdownKey,
              onTap: _toggleDropdown,
              borderRadius: widget.borderRadius ?? BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: effectiveWidth,
                height: widget.height ?? 48,
                padding: widget.padding ??
                    EdgeInsets.symmetric(
                      horizontal: (widget.height != null && widget.height! < 42) ? 12 : 14,
                    ),
                decoration: widget.decoration ??
                    BoxDecoration(
                      color: widget.isDark
                          ? (_isOpen
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.white.withValues(alpha: 0.04))
                          : (_isOpen
                              ? Colors.grey.withValues(alpha: 0.08)
                              : Colors.white),
                      borderRadius:
                          widget.borderRadius ?? BorderRadius.circular(12),
                      border: Border.all(
                        color: _isOpen
                            ? AppColors.primary
                            : (widget.showBorder
                                ? (widget.isDark
                                    ? Colors.white24
                                    : Colors.black12)
                                : Colors.transparent),
                        width: _isOpen ? 1.5 : 1.0,
                      ),
                      boxShadow: _isOpen && !widget.isDark
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.12),
                                blurRadius: 8,
                                spreadRadius: 1,
                                offset: const Offset(0, 1),
                              )
                            ]
                          : null,
                    ),
                child: Row(
                  children: [
                    if (widget.leadingBuilder != null && widget.value != null) ...[
                      widget.leadingBuilder!(widget.value as T),
                      const SizedBox(width: 8),
                    ] else if (widget.prefixIcon != null) ...[
                      Icon(
                        widget.prefixIcon,
                        size: (widget.height != null && widget.height! < 42) ? 16 : 18,
                        color: isSelected
                            ? AppColors.primary
                            : (widget.isDark
                                ? Colors.white54
                                : Colors.grey.shade500),
                      ),
                      SizedBox(width: (widget.height != null && widget.height! < 42) ? 8 : 10),
                    ],
                    Expanded(
                      child: Text(
                        displayText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (widget.height != null && widget.height! < 42) ? 13 : 14,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.normal,
                          color: isSelected
                              ? (widget.isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A))
                              : (widget.isDark
                                  ? Colors.white54
                                  : Colors.grey.shade500),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedRotation(
                      turns: _isOpen ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: (widget.height != null && widget.height! < 42) ? 15 : 18,
                        color: _isOpen
                            ? AppColors.primary
                            : (widget.isDark
                                ? Colors.white54
                                : Colors.grey.shade500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    if (widget.label.isEmpty) {
      return childContent;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: widget.isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        const SizedBox(height: 6),
        childContent,
      ],
    );
  }
}

class _HoverDropdownItem<T> extends StatefulWidget {
  final T item;
  final String text;
  final bool isCurrent;
  final bool isDark;
  final VoidCallback onTap;
  final Widget Function(T)? leadingBuilder;

  const _HoverDropdownItem({
    required this.item,
    required this.text,
    required this.isCurrent,
    required this.isDark,
    required this.onTap,
    this.leadingBuilder,
  });

  @override
  State<_HoverDropdownItem<T>> createState() => _HoverDropdownItemState<T>();
}

class _HoverDropdownItemState<T> extends State<_HoverDropdownItem<T>> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (mounted) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted) setState(() => _isHovered = false);
      },
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _isHovered
                ? (widget.isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04))
                : Colors.transparent,
          ),
          child: Row(
            children: [
              if (widget.leadingBuilder != null) ...[
                widget.leadingBuilder!(widget.item),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Text(
                        widget.text,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: widget.isCurrent
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: widget.isCurrent
                              ? AppColors.primary
                              : (widget.isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B)),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: -2,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween<double>(
                              begin: 0.0,
                              end: _isHovered ? 1.0 : 0.0,
                            ),
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOut,
                            builder: (context, value, child) {
                              return FractionallySizedBox(
                                widthFactor: value,
                                child: Container(
                                  height: 1.5,
                                  decoration: BoxDecoration(
                                    color: widget.isCurrent
                                        ? AppColors.primary
                                        : (widget.isDark
                                            ? Colors.white70
                                            : AppColors.primary),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.isCurrent)
                const Icon(
                  LucideIcons.check,
                  size: 16,
                  color: AppColors.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

