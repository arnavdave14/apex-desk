import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../providers/activity_log_provider.dart';
import '../../models/activity_log_model.dart';
import 'desktop_scroll_propagator.dart';
import 'premium_content_card.dart';
import 'premium_list_row.dart';

class RecentActivitySection extends ConsumerStatefulWidget {
  const RecentActivitySection({super.key});

  @override
  ConsumerState<RecentActivitySection> createState() =>
      _RecentActivitySectionState();
}

class _RecentActivitySectionState extends ConsumerState<RecentActivitySection> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }



  @override
  Widget build(BuildContext context) {
    final logs = ref.watch(activityLogProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;

    return PremiumContentCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.activity,
              color: Color(0xFF3B82F6),
              size: 18,
            ),
            title: "Recent Activity",
            iconBackgroundColor: const Color(
              0xFF3B82F6,
            ).withValues(alpha: 0.15),
          ),
          const SizedBox(height: 20),
          if (logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text("No recent activity.")),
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
                  itemCount: logs.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    return _AnimatedActivityRow(
                      log: logs[index],
                      index: index,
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

class _AnimatedActivityRow extends StatefulWidget {
  final ActivityLogModel log;
  final int index;
  final bool isDark;

  const _AnimatedActivityRow({
    required this.log,
    required this.index,
    required this.isDark,
  });

  @override
  State<_AnimatedActivityRow> createState() => _AnimatedActivityRowState();
}

class _AnimatedActivityRowState extends State<_AnimatedActivityRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;
  final bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.2, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    Future.delayed(Duration(milliseconds: 100 * widget.index), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  IconData _getIconForModule(String module) {
    switch (module.toLowerCase()) {
      case 'employee':
        return LucideIcons.userPlus;
      case 'lead':
        return LucideIcons.userCheck;
      case 'project':
        return LucideIcons.briefcase;
      case 'report':
        return LucideIcons.fileText;
      default:
        return LucideIcons.checkCircle;
    }
  }

  Color _getColorForModule(String module) {
    switch (module.toLowerCase()) {
      case 'employee':
        return const Color(0xFF10B981);
      case 'lead':
        return const Color(0xFFF59E0B);
      case 'project':
        return const Color(0xFF8B5CF6);
      case 'report':
        return const Color(0xFF3B82F6);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _getTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return DateFormat('MMM d').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final icon = _getIconForModule(widget.log.module);
    final color = _getColorForModule(widget.log.module);
    final timeStr = _getTimeAgo(widget.log.timestamp);

    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: PremiumListRow(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          onTap: () {
            try {
              switch (widget.log.module.toLowerCase()) {
                case 'employee':
                  context.push('/admin/employees');
                  break;
                case 'lead':
                  context.push('/admin/leads');
                  break;
                case 'project':
                  context.push('/admin/projects');
                  break;
                case 'report':
                  context.push('/admin/reports');
                  break;
              }
            } catch (_) {}
          },
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.log.description,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "By ${widget.log.performedBy}",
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
                opacity: _isHovered ? 1.0 : 0.7,
                duration: const Duration(milliseconds: 160),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _isHovered
                        ? color.withValues(alpha: 0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    timeStr,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: _isHovered
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: _isHovered
                          ? color
                          : (widget.isDark ? Colors.white38 : Colors.black38),
                    ),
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
