import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'desktop_scroll_propagator.dart';

class ActionCenterSection extends ConsumerStatefulWidget {
  const ActionCenterSection({super.key});

  @override
  ConsumerState<ActionCenterSection> createState() =>
      _ActionCenterSectionState();
}

class _ActionCenterSectionState extends ConsumerState<ActionCenterSection> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;

    // Hardcoded for demonstration, ideally these come from a provider
    final pendingActions = [
      {
        'title': 'Leave Requests',
        'subtitle': '3 pending approvals',
        'icon': LucideIcons.calendarClock,
        'route': '/admin/leaves',
        'color': const Color(0xFFF59E0B),
      },
      {
        'title': 'Pending Tickets',
        'subtitle': '5 open IT support tickets',
        'icon': LucideIcons.lifeBuoy,
        'route': '/admin/support',
        'color': const Color(0xFFEF4444),
      },
      {
        'title': 'Employee Verification',
        'subtitle': '2 documents need review',
        'icon': LucideIcons.fileSearch,
        'route': '/admin/employees',
        'color': const Color(0xFF3B82F6),
      },
      {
        'title': 'Pending Feedback',
        'subtitle': '1 new feedback received',
        'icon': LucideIcons.messageSquare,
        'route': '/admin/reports',
        'color': const Color(0xFF8B5CF6),
      },
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  LucideIcons.alertCircle,
                  color: Color(0xFFF59E0B),
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                "Action Center",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (pendingActions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  "No pending actions.",
                  style: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ),
            )
          else
            Builder(
              builder: (context) {
                final list = ListView.separated(
                  controller: _scrollController,
                  shrinkWrap: !isDesktop,
                  physics: isDesktop
                      ? const ClampingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  itemCount: pendingActions.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final action = pendingActions[index];
                    return _ActionItem(
                      title: action['title'] as String,
                      subtitle: action['subtitle'] as String,
                      icon: action['icon'] as IconData,
                      route: action['route'] as String,
                      color: action['color'] as Color,
                      isDark: isDark,
                    );
                  },
                );

                if (isDesktop) {
                  return Expanded(
                    child: DesktopScrollPropagator(
                      childController: _scrollController,
                      child: RawScrollbar(
                        controller: _scrollController,
                        thumbColor: isDark ? Colors.white24 : Colors.black26,
                        radius: const Radius.circular(4),
                        thickness: 4,
                        child: list,
                      ),
                    ),
                  );
                }
                return list;
              },
            ),
        ],
      ),
    );
  }
}

class _ActionItem extends StatefulWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
  final Color color;
  final bool isDark;

  const _ActionItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
    required this.color,
    required this.isDark,
  });

  @override
  State<_ActionItem> createState() => _ActionItemState();
}

class _ActionItemState extends State<_ActionItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          try {
            context.push(widget.route);
          } catch (_) {}
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: _isHovered
                ? (widget.isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : const Color(0xFFF8FAFC))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isHovered
                  ? widget.color.withValues(alpha: 0.3)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: widget.color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(widget.icon, size: 16, color: widget.color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: widget.isDark
                            ? Colors.white54
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                opacity: _isHovered ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  transform: Matrix4.translationValues(
                    _isHovered ? 0 : -4.0,
                    0,
                    0,
                  ),
                  child: Icon(
                    LucideIcons.chevronRight,
                    size: 16,
                    color: widget.color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
