import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/auth_provider.dart';
import '../../services/super_vault_service.dart';
import 'sidebar_toggle_button.dart';
import '../universal_image.dart';

class SidebarHeader extends ConsumerStatefulWidget {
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
  ConsumerState<SidebarHeader> createState() => _SidebarHeaderState();
}

class _SidebarHeaderState extends ConsumerState<SidebarHeader> {
  static const _kAccent = Color(0xFF6366F1);
  bool _isCollapsedLogoHovered = false;
  int _secretTapCount = 0;
  Timer? _secretTapResetTimer;

  @override
  void dispose() {
    _secretTapResetTimer?.cancel();
    super.dispose();
  }

  void _handleSecretLogoTap() {
    final user = ref.read(currentUserProvider).asData?.value;
    if (!isSuperVaultAllowed(user?.email)) return;

    _secretTapResetTimer?.cancel();
    _secretTapCount += 1;
    if (_secretTapCount >= 10) {
      _secretTapCount = 0;
      if (mounted) {
        context.go('/super-vault');
      }
      return;
    }
    _secretTapResetTimer = Timer(const Duration(seconds: 4), () {
      _secretTapCount = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = widget.sidebarSubtleColor.withValues(alpha: 0.15);
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
                  child: Tooltip(
                    message: 'Open sidebar (Ctrl + B)',
                    waitDuration: const Duration(milliseconds: 350),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) =>
                          setState(() => _isCollapsedLogoHovered = true),
                      onExit: (_) =>
                          setState(() => _isCollapsedLogoHovered = false),
                      child: GestureDetector(
                        onTap: widget.onToggle,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: _isCollapsedLogoHovered
                                ? (isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.06))
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            child: _isCollapsedLogoHovered
                                ? Icon(
                                    LucideIcons.panelLeft,
                                    key: const ValueKey('panel_open'),
                                    size: 20,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  )
                                : KeyedSubtree(
                                    key: const ValueKey('logo'),
                                    child: _buildLogoImage(size: 38),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Squircle Modern Brand Logo Pod (10-tap secret entry for authorized admins)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleSecretLogoTap,
                      child: _buildLogoImage(size: 40),
                    ),
                    const SizedBox(width: 12),

                    // Company Name & Subtitle
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.companyName.isNotEmpty
                                ? widget.companyName
                                : "ApexDesk",
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: widget.sidebarTextColor,
                              letterSpacing: -0.3,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.companyTagline.isNotEmpty
                                ? widget.companyTagline
                                : "Enterprise Workspace",
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: widget.sidebarSubtleColor,
                              letterSpacing: -0.1,
                              height: 1.1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Collapse Toggle Button
                    SidebarToggleButton(
                      isCollapsed: false,
                      isDark: isDark,
                      onToggle: widget.onToggle,
                    ),
                  ],
                ),
        ),

        // Translucent Specular Gradient Separator
        Container(
          height: 1,
          margin: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.transparent,
                dividerColor,
                Colors.transparent,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLogoImage({required double size}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.08),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _kAccent.withValues(alpha: isDark ? 0.25 : 0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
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
