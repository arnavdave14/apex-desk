import 'package:flutter/material.dart';

class FooterBottomBar extends StatefulWidget {
  final String version;
  final String companyName;
  final bool isServerOnline;
  final bool isDark;

  const FooterBottomBar({
    super.key,
    required this.version,
    required this.companyName,
    required this.isServerOnline,
    required this.isDark,
  });

  @override
  State<FooterBottomBar> createState() => _FooterBottomBarState();
}

class _FooterBottomBarState extends State<FooterBottomBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = widget.isDark ? Colors.white54 : Colors.black54;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          color: widget.isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
          thickness: 1,
          height: 1,
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 400;
            if (isMobile) {
              return Column(
                children: [
                  _buildVersionText(textColor),
                  const SizedBox(height: 8),
                  _buildServerStatus(),
                  const SizedBox(height: 8),
                  _buildCopyright(textColor),
                ],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildVersionText(textColor),
                _buildServerStatus(),
                _buildCopyright(textColor),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildVersionText(Color textColor) {
    return Text(
      widget.version,
      style: TextStyle(fontSize: 12, color: textColor),
    );
  }

  Widget _buildServerStatus() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "Server",
          style: TextStyle(
            fontSize: 12,
            color: widget.isDark ? Colors.white54 : Colors.black54,
          ),
        ),
        const SizedBox(width: 8),
        AnimatedBuilder(
          animation: _pulseAnimation,
          builder: (context, child) {
            return Opacity(
              opacity: widget.isServerOnline ? _pulseAnimation.value : 1.0,
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.isServerOnline
                      ? const Color(0xFF10B981)
                      : Colors.red,
                  boxShadow: widget.isServerOnline
                      ? [
                          BoxShadow(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.5 * _pulseAnimation.value),
                            blurRadius: 4 * _pulseAnimation.value,
                            spreadRadius: 1 * _pulseAnimation.value,
                          ),
                        ]
                      : [],
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 6),
        Text(
          widget.isServerOnline ? "Online" : "Offline",
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: widget.isServerOnline ? const Color(0xFF10B981) : Colors.red,
          ),
        ),
      ],
    );
  }

  Widget _buildCopyright(Color textColor) {
    return Text(
      "© ${DateTime.now().year} ${widget.companyName}",
      style: TextStyle(fontSize: 12, color: textColor),
    );
  }
}
