import 'package:flutter/material.dart';
import '../common/custom_overlay_dropdown.dart';

class PremiumFilterDropdown<T> extends StatelessWidget {
  final String hint;
  final T? value;
  final List<T> items;
  final String Function(T) itemLabelBuilder;
  final ValueChanged<T?>? onChanged;
  final bool isDark;
  final double height;
  final double borderRadius;
  final IconData? prefixIcon;
  final EdgeInsetsGeometry? padding;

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
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return CustomOverlayDropdown<T>(
      label: "",
      hint: hint,
      value: value,
      items: items,
      itemLabel: itemLabelBuilder,
      onChanged: (val) {
        if (onChanged != null) {
          onChanged!(val);
        }
      },
      isDark: isDark,
      prefixIcon: prefixIcon,
      height: height,
      padding: padding,
      borderRadius: BorderRadius.circular(borderRadius),
    );
  }
}
