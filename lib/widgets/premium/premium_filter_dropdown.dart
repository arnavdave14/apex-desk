import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PremiumFilterDropdown<T> extends StatefulWidget {
  final String hint;
  final T? value;
  final List<T> items;
  final String Function(T) itemLabelBuilder;
  final ValueChanged<T?>? onChanged;
  final bool isDark;
  final double height;
  final double borderRadius;
  final IconData? prefixIcon;

  const PremiumFilterDropdown({
    super.key,
    required this.hint,
    required this.value,
    required this.items,
    required this.itemLabelBuilder,
    required this.onChanged,
    required this.isDark,
    this.height = 48.0,
    this.borderRadius = 12.0,
    this.prefixIcon,
  });

  @override
  State<PremiumFilterDropdown<T>> createState() => _PremiumFilterDropdownState<T>();
}

class _PremiumFilterDropdownState<T> extends State<PremiumFilterDropdown<T>> {
  bool _isHovered = false;
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF6366F1);
    final borderColor = _isOpen
        ? primaryColor
        : (_isHovered
            ? (widget.isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1))
            : (widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)));

    final bgColor = widget.isDark ? const Color(0xFF1E293B) : Colors.white;
    final currentLabel = widget.value != null ? widget.itemLabelBuilder(widget.value as T) : widget.hint;
    final isSelected = widget.value != null && currentLabel != 'All';

    return LayoutBuilder(
      builder: (context, constraints) {
        return MouseRegion(
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          cursor: SystemMouseCursors.click,
          child: PopupMenuButton<T>(
            tooltip: '',
            offset: const Offset(0, 52),
            elevation: 6,
            constraints: BoxConstraints.tightFor(width: constraints.maxWidth),
            shadowColor: Colors.black.withValues(alpha: 0.25),
            surfaceTintColor: Colors.transparent,
            color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
            shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          side: BorderSide(
            color: widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            width: 1.0,
          ),
        ),
        onOpened: () => setState(() => _isOpen = true),
        onCanceled: () => setState(() => _isOpen = false),
        onSelected: (T val) {
          setState(() => _isOpen = false);
          widget.onChanged?.call(val);
        },
        itemBuilder: (BuildContext context) {
          return widget.items.map((T item) {
            final isItemActive = widget.value == item;
            final label = widget.itemLabelBuilder(item);

            return PopupMenuItem<T>(
              value: item,
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isItemActive
                      ? primaryColor.withValues(alpha: 0.1)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isItemActive ? FontWeight.w600 : FontWeight.w500,
                          color: isItemActive
                              ? primaryColor
                              : (widget.isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B)),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isItemActive)
                      Icon(
                        LucideIcons.check,
                        size: 15,
                        color: primaryColor,
                      ),
                  ],
                ),
              ),
            );
          }).toList();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color: borderColor,
              width: _isOpen ? 1.5 : 1.0,
            ),
            boxShadow: _isOpen
                ? [
                    BoxShadow(
                      color: primaryColor.withValues(alpha: 0.12),
                      blurRadius: 8,
                      spreadRadius: 1,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (widget.prefixIcon != null) ...[
                Icon(
                  widget.prefixIcon,
                  size: 16,
                  color: isSelected
                      ? primaryColor
                      : (widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  currentLabel == 'All' ? '${widget.hint}: All' : currentLabel,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected
                        ? (widget.isDark ? Colors.white : primaryColor)
                        : (widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              AnimatedRotation(
                turns: _isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  LucideIcons.chevronDown,
                  size: 16,
                  color: _isOpen
                      ? primaryColor
                      : (widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }
}
