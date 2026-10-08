import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_colors.dart';

/// ApexMenuItem represents a single item inside an [ApexActionMenu].
class ApexMenuItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final Color? textColor;
  final bool isDestructive;

  const ApexMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.iconColor,
    this.textColor,
    this.isDestructive = false,
  });
}

/// Standard ApexDesk rounded border for popups (14px).
ShapeBorder apexPopupMenuShape(bool isDark) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(14),
  side: BorderSide(
    color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
    width: 1.0,
  ),
);

/// A reusable hoverable menu item tile featuring the signature ApexDesk
/// progressive blue expanding underline hover animation (0% -> 100% width).
class ApexMenuHoverTile extends StatefulWidget {
  final String label;
  final bool isDark;
  final Widget? leading;
  final IconData? icon;
  final Color? iconColor;
  final Color? textColor;
  final Widget? trailing;
  final String? subtitle;
  final bool isSelected;
  final bool isDestructive;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const ApexMenuHoverTile({
    super.key,
    required this.label,
    required this.isDark,
    this.leading,
    this.icon,
    this.iconColor,
    this.textColor,
    this.trailing,
    this.subtitle,
    this.isSelected = false,
    this.isDestructive = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.fontSize = 13,
  });

  @override
  State<ApexMenuHoverTile> createState() => _ApexMenuHoverTileState();
}

class _ApexMenuHoverTileState extends State<ApexMenuHoverTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    Color effectiveColor;
    if (widget.isDestructive) {
      effectiveColor = AppColors.error;
    } else if (widget.isSelected) {
      effectiveColor = AppColors.primary;
    } else if (widget.textColor != null) {
      effectiveColor = widget.textColor!;
    } else {
      effectiveColor = widget.isDark ? Colors.white : const Color(0xFF1E293B);
    }

    final accentUnderlineColor = widget.isDestructive
        ? AppColors.error
        : AppColors.primary;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted && _isHovered) setState(() => _isHovered = false);
      },
      child: Container(
        padding: widget.padding,
        color: _isHovered
            ? (widget.isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.black.withValues(alpha: 0.03))
            : Colors.transparent,
        child: Row(
          children: [
            if (widget.leading != null) ...[
              widget.leading!,
              const SizedBox(width: 10),
            ] else if (widget.icon != null) ...[
              Icon(
                widget.icon,
                size: 15,
                color: widget.iconColor ??
                    (widget.isDestructive
                        ? AppColors.error
                        : widget.isSelected
                            ? AppColors.primary
                            : (widget.isDark ? Colors.white70 : const Color(0xFF64748B))),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Text(
                          widget.label,
                          style: TextStyle(
                            fontSize: widget.fontSize,
                            fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                            color: effectiveColor,
                          ),
                          maxLines: 1,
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
                              builder: (context, factor, child) {
                                return FractionallySizedBox(
                                  widthFactor: factor,
                                  child: Container(
                                    height: 1.5,
                                    decoration: BoxDecoration(
                                      color: accentUnderlineColor,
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
                  if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: widget.isDark ? Colors.white54 : Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 8),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Reusable ApexDesk Action Menu:
/// 1. Uses an [OverlayPortal] instead of modal [PopupMenuButton] so the page NEVER freezes/gets stuck when opened.
/// 2. Background scroll events (mouse wheel, gestures, trackpad) instantly dismiss the menu and continue scrolling smoothly without any interruption.
/// 3. Opens cleanly below or above the trigger button, automatically adjusting to screen bounds.
/// 4. Retains 14px rounded styling, dark/light theme elevation, and signature blue hover underline animation.
class ApexActionMenu<T> extends StatefulWidget {
  final Widget child;
  final List<ApexMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final double minWidth;
  final Offset offset;

  const ApexActionMenu({
    super.key,
    required this.child,
    required this.items,
    required this.onSelected,
    this.minWidth = 160,
    this.offset = const Offset(0, 6),
  });

  @override
  State<ApexActionMenu<T>> createState() => _ApexActionMenuState<T>();
}

class _ApexActionMenuState<T> extends State<ApexActionMenu<T>>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _portalController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _menuKey = GlobalKey();

  late AnimationController _animController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;

  bool _isOpen = false;
  DateTime? _lastClosedAt;

  Alignment _targetAnchor = Alignment.bottomRight;
  Alignment _followerAnchor = Alignment.topRight;
  Offset _effectiveOffset = const Offset(0, 6);

  ScrollPosition? _scrollPosition;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setupScrollListener();
  }

  void _setupScrollListener() {
    final newPosition = Scrollable.maybeOf(context)?.position;
    if (_scrollPosition != newPosition) {
      _scrollPosition?.removeListener(_onAncestorScroll);
      _scrollPosition = newPosition;
      _scrollPosition?.addListener(_onAncestorScroll);
    }
  }

  void _removeScrollListener() {
    _scrollPosition?.removeListener(_onAncestorScroll);
    _scrollPosition = null;
  }

  void _onAncestorScroll() {
    if (_isOpen) {
      _hideMenu();
    }
  }

  void _updatePosition() {
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox != null && renderBox.hasSize) {
      final origin = renderBox.localToGlobal(Offset.zero);
      final size = renderBox.size;
      final screenSize = MediaQuery.of(context).size;

      final isRightSide = (origin.dx + size.width / 2) > (screenSize.width / 2);
      final fitsOnRight = (screenSize.width - origin.dx) >= (widget.minWidth + 20);

      final estimatedHeight = widget.items.length * 40.0 + 20.0;
      final fitsBelow = (screenSize.height - (origin.dy + size.height)) >= estimatedHeight;

      if (isRightSide || !fitsOnRight) {
        if (fitsBelow) {
          _targetAnchor = Alignment.bottomRight;
          _followerAnchor = Alignment.topRight;
          _effectiveOffset = widget.offset;
        } else {
          _targetAnchor = Alignment.topRight;
          _followerAnchor = Alignment.bottomRight;
          _effectiveOffset = Offset(widget.offset.dx, -widget.offset.dy);
        }
      } else {
        if (fitsBelow) {
          _targetAnchor = Alignment.bottomLeft;
          _followerAnchor = Alignment.topLeft;
          _effectiveOffset = widget.offset;
        } else {
          _targetAnchor = Alignment.topLeft;
          _followerAnchor = Alignment.bottomLeft;
          _effectiveOffset = Offset(widget.offset.dx, -widget.offset.dy);
        }
      }
    }
  }

  void _showMenu() {
    if (!mounted) return;
    _updatePosition();
    _isOpen = true;
    _portalController.show();
    _animController.forward(from: 0.0);
  }

  void _hideMenu() {
    if (!_isOpen) return;
    _lastClosedAt = DateTime.now();
    _isOpen = false;
    _portalController.hide();
    if (mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _toggleMenu() {
    if (_isOpen) {
      _hideMenu();
    } else {
      if (_lastClosedAt != null &&
          DateTime.now().difference(_lastClosedAt!).inMilliseconds < 150) {
        return;
      }
      _showMenu();
    }
  }

  @override
  void dispose() {
    _removeScrollListener();
    if (_portalController.isShowing) {
      _portalController.hide();
    }
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return OverlayPortal(
      controller: _portalController,
      overlayChildBuilder: (overlayContext) {
        return Stack(
          children: [
            // Translucent backdrop listener:
            // 1. Closes menu on outside click without blocking other buttons
            // 2. Closes menu instantly on mouse scroll without blocking page scroll
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (event) {
                  final renderBox =
                      _menuKey.currentContext?.findRenderObject() as RenderBox?;
                  if (renderBox != null && renderBox.hasSize) {
                    final localPos = renderBox.globalToLocal(event.position);
                    if (renderBox.paintBounds.contains(localPos)) {
                      return; // Click is inside the menu
                    }
                  }
                  _hideMenu();
                },
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent) {
                    _hideMenu();
                  }
                },
                onPointerPanZoomStart: (_) => _hideMenu(),
                child: const SizedBox.expand(),
              ),
            ),
            // Follower containing the dropdown card:
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: _targetAnchor,
              followerAnchor: _followerAnchor,
              offset: _effectiveOffset,
              child: Align(
                alignment: _followerAnchor,
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: ScaleTransition(
                    scale: _scaleAnimation,
                    alignment: _followerAnchor,
                    child: Focus(
                      autofocus: true,
                      onKeyEvent: (node, event) {
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.escape) {
                          _hideMenu();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            _hideMenu();
                          }
                        },
                        child: Material(
                          key: _menuKey,
                          type: MaterialType.transparency,
                          child: Container(
                            constraints: BoxConstraints(minWidth: widget.minWidth),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : const Color(0xFFE2E8F0),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: isDark ? 0.45 : 0.12,
                                  ),
                                  blurRadius: 18,
                                  spreadRadius: 1,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: IntrinsicWidth(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 5),
                                    for (final item in widget.items)
                                      InkWell(
                                        onTap: () {
                                          _hideMenu();
                                          widget.onSelected(item.value);
                                        },
                                        hoverColor: Colors.transparent,
                                        splashColor: isDark
                                            ? Colors.white.withValues(alpha: 0.05)
                                            : Colors.black.withValues(alpha: 0.04),
                                        highlightColor: Colors.transparent,
                                        child: ApexMenuHoverTile(
                                          label: item.label,
                                          icon: item.icon,
                                          iconColor: item.iconColor,
                                          textColor: item.textColor,
                                          isDestructive: item.isDestructive,
                                          isDark: isDark,
                                        ),
                                      ),
                                    const SizedBox(height: 5),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleMenu,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
