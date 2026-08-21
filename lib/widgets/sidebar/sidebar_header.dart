import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'sidebar_tooltip.dart';

class SidebarHeader extends StatefulWidget {
  final bool isCollapsed;
  final String companyName;
  final String companyTagline;
  final String logoUrl;
  final Color sidebarTextColor;
  final Color sidebarSubtleColor;
  final VoidCallback onToggle;

  const SidebarHeader({
    super.key,
    required this.isCollapsed,
    required this.companyName,
    required this.companyTagline,
    required this.logoUrl,
    required this.sidebarTextColor,
    required this.sidebarSubtleColor,
    required this.onToggle,
  });

  @override
  State<SidebarHeader> createState() => _SidebarHeaderState();
}

class _SidebarHeaderState extends State<SidebarHeader> {
  static const _kAccent = Color(0xFF6366F1);

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOutCubic,
      height: 68,
      padding: EdgeInsets.symmetric(horizontal: widget.isCollapsed ? 0 : 16),
      alignment: widget.isCollapsed ? Alignment.center : Alignment.centerLeft,
      child: Row(
        mainAxisAlignment: widget.isCollapsed
            ? MainAxisAlignment.center
            : MainAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.8, end: 1.0).animate(animation),
                child: child,
              ),
            ),
            child: widget.isCollapsed
                ? Container(
                    key: const ValueKey('collapsed_icon'),
                    alignment: Alignment.center,
                    child: SidebarTooltip(
                      message: 'Expand Sidebar (Ctrl + B)',
                      isCollapsed: true,
                      child: InkWell(
                        onTap: widget.onToggle,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          child: AnimatedRotation(
                            turns: 0.0,
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeInOutCubic,
                            child: Icon(
                              LucideIcons.chevronRight,
                              size: 22,
                              color: widget.sidebarSubtleColor,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : _buildLogoCard(key: const ValueKey('expanded_logo')),
          ),
          if (!widget.isCollapsed)
            Expanded(
              child: ClipRect(
                child: AnimatedOpacity(
                  opacity: widget.isCollapsed ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 150),
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 0,
                    maxWidth: 220,
                    child: Row(
                      children: [
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.companyName,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: widget.sidebarTextColor,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.companyTagline,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: widget.sidebarSubtleColor,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        _buildCollapseButton(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLogoCard({Key? key}) {
    return Container(
      key: key,
      child: Center(
        child: widget.logoUrl.isNotEmpty
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  widget.logoUrl,
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (context, err, stack) => Image.asset(
                    'assets/images/logo2.png',
                    width: 56,
                    height: 56,
                    fit: BoxFit.contain,
                    errorBuilder: (context, err, stack) => const Icon(
                      LucideIcons.hexagon,
                      color: _kAccent,
                      size: 32,
                    ),
                  ),
                ),
              )
            : Image.asset(
                'assets/images/logo2.png',
                width: 56,
                height: 56,
                fit: BoxFit.contain,
                errorBuilder: (context, err, stack) => const Icon(
                  LucideIcons.hexagon,
                  color: _kAccent,
                  size: 32,
                ),
              ),
      ),
    );
  }

  Widget _buildCollapseButton() {
    return Tooltip(
      message: 'Collapse Sidebar (Ctrl + B)',
      child: InkWell(
        onTap: widget.onToggle,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: AnimatedRotation(
            turns:
                0.5, // chevronLeft when expanded (180° rotation of chevronRight)
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOutCubic,
            child: Icon(
              LucideIcons.chevronRight,
              size: 20,
              color: widget.sidebarSubtleColor,
            ),
          ),
        ),
      ),
    );
  }
}
