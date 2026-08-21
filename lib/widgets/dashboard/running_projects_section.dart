import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../../providers/projects_provider.dart';
import 'package:intl/intl.dart';
import 'desktop_scroll_propagator.dart';
import 'premium_content_card.dart';
import 'premium_list_row.dart';

class RunningProjectsSection extends ConsumerStatefulWidget {
  const RunningProjectsSection({super.key});

  @override
  ConsumerState<RunningProjectsSection> createState() =>
      _RunningProjectsSectionState();
}

class _RunningProjectsSectionState
    extends ConsumerState<RunningProjectsSection> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allProjects = ref.watch(dynamicProjectsProvider);
    final isDesktop = MediaQuery.of(context).size.width > 1000;

    // Filter to running projects
    final runningProjects = allProjects
        .where((p) => p.status == 'In Progress' || p.status == 'Planning')
        .toList();

    return PremiumContentCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.briefcase,
              color: Color(0xFF8B5CF6),
              size: 18,
            ),
            title: "Running Projects",
            iconBackgroundColor: const Color(
              0xFF8B5CF6,
            ).withValues(alpha: 0.15),
            trailing: runningProjects.isNotEmpty
                ? TextButton(
                    onPressed: () => context.push('/admin/projects'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF8B5CF6),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    child: const Text("View All"),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 20),
          if (runningProjects.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      LucideIcons.coffee,
                      size: 32,
                      color: isDark ? Colors.white24 : Colors.black26,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      "No running projects at the moment.",
                      style: TextStyle(
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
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
                  itemCount: runningProjects.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final project = runningProjects[index];
                    return _ProjectRow(
                      name: project.projectName,
                      progress: project.progressFraction,
                      status: project.status,
                      deadline: DateFormat(
                        'MMM dd, yyyy',
                      ).format(project.deadline),
                      route: '/admin/projects',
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

class _ProjectRow extends StatefulWidget {
  final String name;
  final double progress;
  final String status;
  final String deadline;
  final String route;
  final bool isDark;

  const _ProjectRow({
    required this.name,
    required this.progress,
    required this.status,
    required this.deadline,
    required this.route,
    required this.isDark,
  });

  @override
  State<_ProjectRow> createState() => _ProjectRowState();
}

class _ProjectRowState extends State<_ProjectRow> {
  bool _isHovered = false;

  Color _getStatusColor(String status) {
    if (status == 'Completed') return const Color(0xFF10B981);
    if (status == 'In Progress') return const Color(0xFF8B5CF6);
    if (status == 'Planning') return const Color(0xFFF59E0B);
    return const Color(0xFF64748B);
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _getStatusColor(widget.status);

    return PremiumListRow(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      onTap: () {
        try {
          context.push(widget.route);
        } catch (_) {}
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: widget.isDark
                          ? Colors.white
                          : const Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(
                      alpha: _isHovered ? 0.15 : 0.1,
                    ),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _isHovered
                          ? statusColor.withValues(alpha: 0.3)
                          : Colors.transparent,
                    ),
                    boxShadow: _isHovered
                        ? [
                            BoxShadow(
                              color: statusColor.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: Offset.zero,
                            ),
                          ]
                        : [],
                  ),
                  child: Text(
                    widget.status,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: _isHovered ? 24 : 0,
                  margin: EdgeInsets.only(left: _isHovered ? 8 : 0),
                  curve: Curves.easeOutCubic,
                  child: ClipRect(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Icon(
                        LucideIcons.arrowRight,
                        size: 16,
                        color: const Color(0xFF8B5CF6).withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "Progress",
                            style: TextStyle(
                              fontSize: 11,
                              color: widget.isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          Text(
                            "${(widget.progress * 100).toInt()}%",
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: widget.isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: widget.progress),
                          duration: const Duration(milliseconds: 800),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) {
                            return LinearProgressIndicator(
                              value: value,
                              minHeight: 4,
                              backgroundColor: widget.isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.black.withValues(alpha: 0.05),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _isHovered
                                    ? const Color(0xFF8B5CF6)
                                    : const Color(
                                        0xFF8B5CF6,
                                      ).withValues(alpha: 0.7),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.calendar,
                          size: 12,
                          color: widget.isDark
                              ? Colors.white38
                              : Colors.black38,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.deadline,
                          style: TextStyle(
                            fontSize: 11,
                            color: widget.isDark
                                ? Colors.white54
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
