import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'task_workspace_overlay.dart';

class OverviewSection extends StatelessWidget {
  final int totalLeads;
  final int pendingFollowUps;
  final int pendingQuotations;
  final int runningProjects;
  final int totalEmployees;
  final int presentEmployees;
  final int completedTasks;
  final int personalPendingCount;
  final int assignedPendingCount;

  const OverviewSection({
    super.key,
    required this.totalLeads,
    required this.pendingFollowUps,
    required this.pendingQuotations,
    required this.runningProjects,
    this.totalEmployees = 18,
    this.presentEmployees = 16,
    this.completedTasks = 0,
    this.personalPendingCount = 0,
    this.assignedPendingCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 900;
        final isTablet =
            constraints.maxWidth > 500 && constraints.maxWidth <= 900;

        if (isDesktop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SmartMetricCard(
                  value: totalEmployees.toString().padLeft(2, '0'),
                  label: "Employees",
                  icon: LucideIcons.users,
                  iconColor: const Color(0xFF4F46E5),
                  route: '/admin/employees',
                  previewContent: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Present: $presentEmployees",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF10B981),
                        ),
                      ),
                      Text(
                        "Absent: ${totalEmployees - presentEmployees}",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SmartMetricCard(
                  value: totalLeads.toString().padLeft(2, '0'),
                  label: "Total Leads",
                  icon: LucideIcons.user,
                  iconColor: const Color(0xFFF59E0B),
                  route: '/admin/leads',
                  previewContent: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Pending: $pendingFollowUps",
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                      const Text(
                        "Active: 5",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SmartMetricCard(
                  value: runningProjects.toString().padLeft(2, '0'),
                  label: "Running Projects",
                  icon: LucideIcons.briefcase,
                  iconColor: const Color(0xFF8B5CF6),
                  route: '/admin/projects',
                  previewContent: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "On Track: 3",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF10B981),
                        ),
                      ),
                      const Text(
                        "At Risk: 1",
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: SmartMetricCard(
                  value: pendingQuotations.toString().padLeft(2, '0'),
                  label: "Today's Tasks",
                  icon: LucideIcons.checkSquare,
                  iconColor: const Color(0xFF10B981),
                  route: '/admin/tasks',
                  useOverlay: true,
                  showViewDetails: false,
                  previewContent: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text("👤 ", style: TextStyle(fontSize: 12)),
                          const Text(
                            "Personal  ",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          Text(
                            "Pending: $personalPendingCount",
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Text("👥 ", style: TextStyle(fontSize: 12)),
                          const Text(
                            "Assigned  ",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                          ),
                          Text(
                            "Pending: $assignedPendingCount",
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFF59E0B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        } else if (isTablet) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SmartMetricCard(
                      value: totalEmployees.toString().padLeft(2, '0'),
                      label: "Employees",
                      icon: LucideIcons.users,
                      iconColor: const Color(0xFF4F46E5),
                      route: '/admin/employees',
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SmartMetricCard(
                      value: totalLeads.toString().padLeft(2, '0'),
                      label: "Total Leads",
                      icon: LucideIcons.user,
                      iconColor: const Color(0xFFF59E0B),
                      route: '/admin/leads',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SmartMetricCard(
                      value: runningProjects.toString().padLeft(2, '0'),
                      label: "Running Projects",
                      icon: LucideIcons.briefcase,
                      iconColor: const Color(0xFF8B5CF6),
                      route: '/admin/projects',
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SmartMetricCard(
                      value: pendingQuotations.toString().padLeft(2, '0'),
                      label: "Today's Tasks",
                      icon: LucideIcons.checkSquare,
                      iconColor: const Color(0xFF10B981),
                      route: '/admin/tasks',
                      showViewDetails: false,
                    ),
                  ),
                ],
              ),
            ],
          );
        } else {
          return Column(
            children: [
              SmartMetricCard(
                value: totalEmployees.toString().padLeft(2, '0'),
                label: "Employees",
                icon: LucideIcons.users,
                iconColor: const Color(0xFF4F46E5),
                route: '/admin/employees',
                isFullWidth: true,
              ),
              const SizedBox(height: 12),
              SmartMetricCard(
                value: totalLeads.toString().padLeft(2, '0'),
                label: "Total Leads",
                icon: LucideIcons.user,
                iconColor: const Color(0xFFF59E0B),
                route: '/admin/leads',
                isFullWidth: true,
              ),
              const SizedBox(height: 12),
              SmartMetricCard(
                value: runningProjects.toString().padLeft(2, '0'),
                label: "Running Projects",
                icon: LucideIcons.briefcase,
                iconColor: const Color(0xFF8B5CF6),
                route: '/admin/projects',
                isFullWidth: true,
              ),
              const SizedBox(height: 12),
              SmartMetricCard(
                value: pendingQuotations.toString().padLeft(2, '0'),
                label: "Today's Tasks",
                icon: LucideIcons.checkSquare,
                iconColor: const Color(0xFF10B981),
                route: '/admin/tasks',
                isFullWidth: true,
                showViewDetails: false,
                useOverlay: true,
              ),
            ],
          );
        }
      },
    );
  }
}

class SmartMetricCard extends StatefulWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color iconColor;
  final String route;
  final Widget? previewContent;
  final bool isFullWidth;
  final bool showViewDetails;

  /// When true, opens the Task Workspace overlay instead of pushing a route.
  final bool useOverlay;

  const SmartMetricCard({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.route,
    this.previewContent,
    this.isFullWidth = false,
    this.showViewDetails = true,
    this.useOverlay = false,
  });

  @override
  State<SmartMetricCard> createState() => _SmartMetricCardState();
}

class _SmartMetricCardState extends State<SmartMetricCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  bool _isPressed = false;
  late AnimationController _hoverController;

  @override
  void initState() {
    super.initState();
    _hoverController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    _hoverController.dispose();
    super.dispose();
  }

  void _onHover(bool isHovered) {
    setState(() => _isHovered = isHovered);
    if (isHovered) {
      _hoverController.forward();
    } else {
      _hoverController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    final targetScale = _isPressed ? 0.985 : (_isHovered ? 1.02 : 1.00);

    return MouseRegion(
      onEnter: (_) => _onHover(true),
      onExit: (_) => _onHover(false),
      cursor: SystemMouseCursors.click,
      child: Listener(
        onPointerDown: (_) {
          if (mounted) setState(() => _isPressed = true);
        },
        onPointerUp: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        onPointerCancel: (_) {
          if (mounted) setState(() => _isPressed = false);
        },
        child: AnimatedScale(
          scale: targetScale,
          duration: Duration(milliseconds: _isPressed ? 100 : 180),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: 185,
            width: widget.isFullWidth ? double.infinity : null,
            decoration: BoxDecoration(
              color: _isHovered
                  ? (isDark
                        ? Colors.white.withValues(alpha: 0.02)
                        : widget.iconColor.withValues(alpha: 0.02))
                  : surfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isHovered
                    ? widget.iconColor.withValues(alpha: 0.4)
                    : Colors.transparent,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: _isHovered
                      ? widget.iconColor.withValues(alpha: 0.15)
                      : Colors.black.withValues(
                          alpha: _isPressed ? 0.06 : 0.03,
                        ),
                  blurRadius: _isPressed ? 4 : (_isHovered ? 16 : 4),
                  offset: _isPressed
                      ? const Offset(0, 2)
                      : (_isHovered ? const Offset(0, 8) : const Offset(0, 2)),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.hardEdge,
              child: InkWell(
                onTap: () {
                  if (widget.useOverlay) {
                    showTaskWorkspace(context);
                  } else {
                    try {
                      context.push(widget.route);
                    } catch (_) {}
                  }
                },
                hoverColor: Colors.transparent,
                splashColor: widget.iconColor.withValues(alpha: 0.1),
                highlightColor: widget.iconColor.withValues(alpha: 0.05),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: widget.iconColor.withValues(
                                alpha: _isHovered ? 0.25 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: AnimatedScale(
                              scale: _isHovered ? 1.08 : 1.00,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: Icon(
                                widget.icon,
                                color: widget.iconColor,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Builder(
                                  builder: (context) {
                                    final numValue = int.tryParse(widget.value);
                                    if (numValue != null) {
                                      return TweenAnimationBuilder<double>(
                                        tween: Tween<double>(
                                          begin: numValue.toDouble(),
                                          end: numValue.toDouble(),
                                        ),
                                        duration: const Duration(
                                          milliseconds: 600,
                                        ),
                                        curve: Curves.easeOutCubic,
                                        builder: (context, val, child) {
                                          return Text(
                                            val.toInt().toString().padLeft(
                                              2,
                                              '0',
                                            ),
                                            style: TextStyle(
                                              fontSize: 28,
                                              fontWeight: FontWeight.bold,
                                              height: 1.1,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF1E293B),
                                            ),
                                          );
                                        },
                                      );
                                    }
                                    return Text(
                                      widget.value,
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        height: 1.1,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF1E293B),
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  widget.label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (widget.previewContent != null)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 1,
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.1)
                                    : Colors.black.withValues(alpha: 0.08),
                              ),
                              const SizedBox(height: 10),
                              widget.previewContent!,
                              const Spacer(),
                              if (widget.showViewDetails)
                                Row(
                                  children: [
                                    Text(
                                      "View Details",
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: widget.iconColor,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    AnimatedBuilder(
                                      animation: _hoverController,
                                      builder: (context, child) {
                                        return Transform.translate(
                                          offset: Offset(
                                            _hoverController.value * 4,
                                            0,
                                          ),
                                          child: Icon(
                                            LucideIcons.arrowRight,
                                            size: 14,
                                            color: widget.iconColor,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
