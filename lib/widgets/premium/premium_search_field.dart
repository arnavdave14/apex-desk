import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PremiumSearchField extends StatefulWidget {
  final String hintText;
  final bool isDark;
  final ValueChanged<String>? onChanged;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final double height;
  final double borderRadius;

  const PremiumSearchField({
    super.key,
    required this.hintText,
    required this.isDark,
    this.onChanged,
    this.controller,
    this.focusNode,
    this.height = 44.0,
    this.borderRadius = 14.0,
  });

  @override
  State<PremiumSearchField> createState() => _PremiumSearchFieldState();
}

class _PremiumSearchFieldState extends State<PremiumSearchField> {
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _isFocused = false;
  bool _isHovered = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _controller = widget.controller ?? TextEditingController();
    _controller.addListener(_onTextChanged);
    _hasText = _controller.text.isNotEmpty;
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    _controller.removeListener(_onTextChanged);
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() {
        _isFocused = _focusNode.hasFocus;
      });
    }
  }

  void _onTextChanged() {
    final hasText = _controller.text.isNotEmpty;
    if (_hasText != hasText && mounted) {
      setState(() {
        _hasText = hasText;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = const Color(0xFF6366F1);
    final isDark = widget.isDark;

    final borderColor = _isFocused
        ? primaryColor
        : (_isHovered
            ? (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1))
            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)));

    final bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    final iconColor = _isFocused
        ? primaryColor
        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));

    return MouseRegion(
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
      child: SizedBox(
        height: widget.height,
        child: TextField(
          controller: _controller,
          focusNode: _focusNode,
          onChanged: widget.onChanged,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
          ),
          cursorColor: primaryColor,
          textAlignVertical: TextAlignVertical.center,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: bgColor,
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            hintText: widget.hintText,
            hintStyle: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.normal,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
            prefixIcon: Padding(
              padding: EdgeInsets.only(
                left: widget.height < 44 ? 12 : 14,
                right: widget.height < 44 ? 8 : 10,
              ),
              child: Icon(
                LucideIcons.search,
                size: widget.height < 44 ? 17 : 20,
                color: iconColor,
              ),
            ),
            prefixIconConstraints: BoxConstraints(
              minWidth: widget.height < 44 ? widget.height : 44,
              minHeight: widget.height < 44 ? widget.height : 44,
            ),
            suffixIcon: _hasText
                ? Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: IconButton(
                      icon: Icon(
                        LucideIcons.x,
                        size: widget.height < 44 ? 14 : 16,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                      tooltip: 'Clear search',
                      splashRadius: 16,
                      padding: EdgeInsets.zero,
                      constraints: BoxConstraints(
                        minWidth: widget.height < 44 ? 28 : 36,
                        minHeight: widget.height < 44 ? 28 : 36,
                      ),
                      onPressed: () {
                        _controller.clear();
                        widget.onChanged?.call('');
                      },
                    ),
                  )
                : null,
            suffixIconConstraints: BoxConstraints(
              minWidth: widget.height < 44 ? 32 : 36,
              minHeight: widget.height < 44 ? 32 : 36,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              borderSide: BorderSide(color: borderColor, width: 1.0),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              borderSide: BorderSide(color: borderColor, width: 1.0),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              borderSide: BorderSide(color: primaryColor, width: 1.5),
            ),
            errorBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }
}
