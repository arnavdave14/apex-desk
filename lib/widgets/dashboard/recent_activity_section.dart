import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/activity_log_model.dart';
import '../../providers/activity_log_provider.dart';
import '../../theme/app_motion.dart';
import '../../utils/activity_log_utils.dart';
import 'desktop_scroll_propagator.dart';
import 'dialogs/full_activity_history_dialog.dart';
import 'premium_content_card.dart';
import '../common/apex_action_menu.dart';

class RecentActivitySection extends ConsumerStatefulWidget {
  const RecentActivitySection({super.key});

  @override
  ConsumerState<RecentActivitySection> createState() =>
      _RecentActivitySectionState();
}

class _RecentActivitySectionState extends ConsumerState<RecentActivitySection> {
  final _scrollController = ScrollController();
  String _selectedFilter = 'All';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<ActivityLogModel> _applyFilter(List<ActivityLogModel> logs) {
    final filtered = logs.where((l) => matchesActivityFilter(l, _selectedFilter)).toList();
    // Keep dashboard lightweight: show top 15 records
    return filtered.take(15).toList();
  }

  String _getEmptyMessage(String filter) {
    if (filter == 'All') return "No recent activity recorded.";
    return "No recent $filter activity recorded.";
  }

  Widget _buildFilterMenu(BuildContext context, bool isDark) {
    const options = ['All', 'Tasks', 'Projects', 'Leaves', 'Attendance', 'Documents'];

    return Theme(
      data: Theme.of(context).copyWith(
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        tooltip: '',
        padding: EdgeInsets.zero,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        shape: apexPopupMenuShape(isDark),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Icon(
              LucideIcons.moreVertical,
              size: 16,
              color: isDark ? Colors.white70 : const Color(0xFF64748B),
            ),
          ),
        ),
        onSelected: (val) {
          setState(() => _selectedFilter = val);
        },
        itemBuilder: (context) {
          return options.map((opt) {
            final isSelected = _selectedFilter == opt;
            return PopupMenuItem<String>(
              value: opt,
              height: 36,
              padding: EdgeInsets.zero,
              child: _ActivityFilterMenuItem(
                label: opt,
                isSelected: isSelected,
                isDark: isDark,
              ),
            );
          }).toList();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allLogs = ref.watch(activityLogProvider);
    final displayedLogs = _applyFilter(allLogs);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width > 1000;

    return PremiumContentCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Recent Activity + Dynamic Count Badge + 3-Dot Filter ─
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
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF3B82F6).withValues(alpha: 0.20),
                    ),
                  ),
                  child: Text(
                    _selectedFilter == 'All'
                        ? 'Total Events: ${displayedLogs.length}'
                        : '$_selectedFilter: ${displayedLogs.length}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF3B82F6),
                    ),
                  ),
                ),
                _buildFilterMenu(context, isDark),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── Activity List / Empty State ───────────────────────────────
          if (displayedLogs.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.activity,
                      size: 32,
                      color: isDark ? Colors.white24 : Colors.black26,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _getEmptyMessage(_selectedFilter),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: Builder(
                builder: (context) {
                  final list = ListView.separated(
                    controller: _scrollController,
                    shrinkWrap: !isDesktop,
                    physics: isDesktop
                        ? const ClampingScrollPhysics()
                        : const NeverScrollableScrollPhysics(),
                    itemCount: displayedLogs.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      return _AdminActivityRow(
                        log: displayedLogs[index],
                        index: index,
                        isDark: isDark,
                      );
                    },
                  );

                  if (isDesktop) {
                    return DesktopScrollPropagator(
                      childController: _scrollController,
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(context)
                            .copyWith(scrollbars: false),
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
            ),

          const SizedBox(height: 10),

          // ── Bottom Link: View All Activity → ──────────────────────────
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              onTap: () => showFullActivityHistoryDialog(context, isAdmin: true),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View All Activity',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF6366F1),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.arrowRight,
                      size: 13,
                      color: isDark
                          ? const Color(0xFF818CF8)
                          : const Color(0xFF6366F1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityFilterMenuItem extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;

  const _ActivityFilterMenuItem({
    required this.label,
    required this.isSelected,
    required this.isDark,
  });

  @override
  State<_ActivityFilterMenuItem> createState() => _ActivityFilterMenuItemState();
}

class _ActivityFilterMenuItemState extends State<_ActivityFilterMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF3B82F6);
    final inactiveColor =
        widget.isDark ? Colors.white70 : const Color(0xFF475569);
    final isHighlighted = widget.isSelected || _isHovered;
    final textColor = isHighlighted
        ? (widget.isSelected
            ? activeColor
            : (widget.isDark ? Colors.white : const Color(0xFF1E293B)))
        : inactiveColor;
    final isUnderlined = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) setState(() => _isHovered = true);
      },
      onExit: (_) {
        if (mounted && _isHovered) setState(() => _isHovered = false);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        color: _isHovered
            ? activeColor.withValues(alpha: 0.05)
            : Colors.transparent,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight:
                    widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                color: textColor,
              ),
            ),
              const SizedBox(height: 3),
              SizedBox(
                height: 2,
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  tween: Tween<double>(
                    begin: 0.0,
                    end: isUnderlined ? 1.0 : 0.0,
                  ),
                  builder: (context, factor, _) {
                    if (factor <= 0.0) return const SizedBox.shrink();
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: factor.clamp(0.0, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: activeColor,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
  }
}

class _AdminActivityRow extends StatefulWidget {
  final ActivityLogModel log;
  final int index;
  final bool isDark;

  const _AdminActivityRow({
    required this.log,
    required this.index,
    required this.isDark,
  });

  @override
  State<_AdminActivityRow> createState() => _AdminActivityRowState();
}

class _AdminActivityRowState extends State<_AdminActivityRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.entrance,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0.04, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.easeOut));
    _fadeAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: AppMotion.easeOut));

    final delay = Duration(milliseconds: widget.index * AppMotion.staggerStepMs);
    Future.delayed(delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = getIconForLog(widget.log);
    final color = getColorForLog(widget.log);
    final category = getCategoryDisplayName(widget.log);
    final timeStr = formatActivityTimestamp(widget.log.timestamp);

    // Leave Overview matching styling
    final defaultBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.02)
        : const Color(0xFFF8FAFC);
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFFAF5FF);

    final defaultBorder = widget.isDark
        ? Colors.white.withValues(alpha: 0.06)
        : const Color(0xFFE2E8F0);
    final hoverBorder = color.withValues(alpha: 0.35);

    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) {
            if (!_isHovered && mounted) setState(() => _isHovered = true);
          },
          onExit: (_) {
            if (_isHovered && mounted) setState(() => _isHovered = false);
          },
          child: GestureDetector(
            onTap: () {
              navigateToActivityEntity(
                context,
                widget.log,
                isAdmin: true,
              );
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _isHovered ? hoverBg : defaultBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _isHovered ? hoverBorder : defaultBorder,
                  width: 1,
                ),
                boxShadow: [
                  if (_isHovered)
                    BoxShadow(
                      color: color.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    )
                  else
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: widget.isDark ? 0.10 : 0.015,
                      ),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, size: 16, color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.log.description,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: widget.isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                category,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: widget.isDark
                                      ? Colors.white60
                                      : const Color(0xFF64748B),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (widget.log.performedBy.isNotEmpty &&
                                widget.log.performedBy.toLowerCase() != 'system') ...[
                              Flexible(
                                child: Text(
                                  " • By ${widget.log.performedBy}",
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: widget.isDark
                                        ? Colors.white38
                                        : const Color(0xFF94A3B8),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _isHovered
                          ? color.withValues(alpha: 0.10)
                          : (widget.isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : Colors.black.withValues(alpha: 0.03)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: _isHovered
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _isHovered
                                ? color
                                : (widget.isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B)),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedSlide(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          offset: Offset(_isHovered ? 0.15 : 0.0, 0),
                          child: Icon(
                            LucideIcons.arrowRight,
                            size: 12,
                            color: _isHovered
                                ? color
                                : (widget.isDark
                                    ? Colors.white24
                                    : Colors.black26),
                          ),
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
    );
  }
}
