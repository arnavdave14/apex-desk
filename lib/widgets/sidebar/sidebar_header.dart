import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'sidebar_tooltip.dart';
import '../universal_image.dart';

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
    final dividerColor = widget.sidebarSubtleColor.withValues(alpha: 0.15);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOutCubic,
          padding: EdgeInsets.fromLTRB(
            widget.isCollapsed ? 8 : 14,
            widget.isCollapsed ? 12 : 16,
            widget.isCollapsed ? 8 : 10,
            widget.isCollapsed ? 12 : 14,
          ),
          child: widget.isCollapsed
              ? Center(
                  child: SidebarTooltip(
                    message: 'Expand Sidebar (Ctrl + B)',
                    isCollapsed: true,
                    child: InkWell(
                      onTap: widget.onToggle,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildLogoImage(size: 38),
                            const SizedBox(height: 6),
                            AnimatedRotation(
                              turns: 0.0,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeInOutCubic,
                              child: Icon(
                                LucideIcons.chevronRight,
                                size: 18,
                                color: widget.sidebarSubtleColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : Stack(
                  children: [
                    // Top Right Rotate Toggle Button
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Tooltip(
                        message: 'Collapse Sidebar (Ctrl + B)',
                        child: InkWell(
                          onTap: widget.onToggle,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: widget.sidebarSubtleColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: AnimatedRotation(
                              turns: 0.5,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeInOutCubic,
                              child: Icon(
                                LucideIcons.chevronRight,
                                size: 18,
                                color: widget.sidebarSubtleColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Top Center Vertically Stacked Branding Section
                    Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Circular Logo Container
                          _buildLogoImage(size: 105),
                          const SizedBox(height: 8),
                          // Company Name Stacked Center Below Logo
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10.0),
                            child: Text(
                              widget.companyName.isNotEmpty ? widget.companyName : "ApexDesk",
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: widget.sidebarTextColor,
                                letterSpacing: -0.3,
                                height: 1.15,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ],
                ),
        ),

        // Neeche Divider Line
        Divider(
          height: 1,
          thickness: 1,
          color: dividerColor,
        ),
      ],
    );
  }

  Widget _buildLogoImage({required double size}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: widget.logoUrl.isNotEmpty
            ? UniversalImage(
                widget.logoUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, err, stack) => _fallbackLogo(size),
              )
            : Image.asset(
                'assets/images/logo2.png',
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, err, stack) => Image.asset(
                  'assets/images/logo.png',
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (context, err, stack) => _fallbackLogo(size),
                ),
              ),
      ),
    );
  }

  Widget _fallbackLogo(double size) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_kAccent, Color(0xFF4F46E5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        LucideIcons.building2,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }
}
