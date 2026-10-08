import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/activity_log_model.dart';
import '../../providers/activity_log_provider.dart';
import '../../utils/activity_log_utils.dart';
import '../dashboard/desktop_scroll_propagator.dart';
import '../dashboard/dialogs/full_activity_history_dialog.dart';
import '../dashboard/premium_content_card.dart';
import '../common/apex_action_menu.dart';

/// Employee Recent Activity Widget — Scoped to employee activity,
/// with fixed card height (320px), internal scroll using DesktopScrollPropagator,
/// dynamic count badge, 3-dot filter menu matching Project Analysis,
/// Leave Overview hover interaction style, progressive timestamps, and full history modal.
class EmployeeRecentActivityWidget extends ConsumerStatefulWidget {
  const EmployeeRecentActivityWidget({super.key});

  @override
  ConsumerState<EmployeeRecentActivityWidget> createState() =>
      _EmployeeRecentActivityWidgetState();
}

class _EmployeeRecentActivityWidgetState
    extends ConsumerState<EmployeeRecentActivityWidget> {
  final _scrollController = ScrollController();
  String _selectedFilter = 'All';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<ActivityLogModel> _applyFilter(List<ActivityLogModel> logs) {
    final filtered =
        logs.where((l) => matchesActivityFilter(l, _selectedFilter)).toList();
    // Keep dashboard lightweight: show top 10 records for employee card height
    return filtered.take(10).toList();
  }

  String _getEmptyMessage(String filter) {
    if (filter == 'All') return "No recent activity recorded.";
    return "No recent $filter activity recorded.";
  }

  Widget _buildFilterMenu(BuildContext context, bool isDark) {
    const options = [
      'All',
      'Tasks',
      'Projects',
      'Leaves',
      'Attendance',
      'Documents'
    ];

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
              child: _EmployeeActivityFilterMenuItem(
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allLogs = ref.watch(activityLogProvider);
    final displayedLogs = _applyFilter(allLogs);

    return Container(
      width: double.infinity,
      height: 340,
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
          const SizedBox(height: 14),

          // ── Activity List / Empty State ───────────────────────────────
          Expanded(
            child: displayedLogs.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.activity,
                          size: 30,
                          color: isDark ? Colors.white24 : Colors.black26,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _getEmptyMessage(_selectedFilter),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  )
                : DesktopScrollPropagator(
                    childController: _scrollController,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context)
                          .copyWith(scrollbars: false),
                      child: RawScrollbar(
                        controller: _scrollController,
                        thumbColor: isDark ? Colors.white24 : Colors.black26,
                        radius: const Radius.circular(4),
                        thickness: 4,
                        child: ListView.separated(
                          controller: _scrollController,
                          physics: const ClampingScrollPhysics(),
                          itemCount: displayedLogs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            return _EmployeeActivityRow(
                              log: displayedLogs[index],
                              isDark: isDark,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
          ),

          const SizedBox(height: 8),

          // ── Bottom Link: View All Activity → ──────────────────────────
          Center(
            child: TextButton(
              onPressed: () =>
                  showFullActivityHistoryDialog(context, isAdmin: false),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF3B82F6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text("View All Activity"),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 14),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployeeActivityFilterMenuItem extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;

  const _EmployeeActivityFilterMenuItem({
    required this.label,
    required this.isSelected,
    required this.isDark,
  });

  @override
  State<_EmployeeActivityFilterMenuItem> createState() =>
      _EmployeeActivityFilterMenuItemState();
}

class _EmployeeActivityFilterMenuItemState
    extends State<_EmployeeActivityFilterMenuItem> {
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

class _EmployeeActivityRow extends StatefulWidget {
  final ActivityLogModel log;
  final bool isDark;

  const _EmployeeActivityRow({
    required this.log,
    required this.isDark,
  });

  @override
  State<_EmployeeActivityRow> createState() => _EmployeeActivityRowState();
}

class _EmployeeActivityRowState extends State<_EmployeeActivityRow> {
  bool _isHovered = false;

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

    return MouseRegion(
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
            isAdmin: false,
          );
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, color: color, size: 14),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.log.description,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      category,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: widget.isDark
                            ? Colors.white60
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: _isHovered
                      ? color.withValues(alpha: 0.10)
                      : (widget.isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.03)),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      timeStr,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight:
                            _isHovered ? FontWeight.w700 : FontWeight.w500,
                        color: _isHovered
                            ? color
                            : (widget.isDark
                                ? Colors.white54
                                : const Color(0xFF64748B)),
                      ),
                    ),
                    const SizedBox(width: 3),
                    AnimatedSlide(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      offset: Offset(_isHovered ? 0.15 : 0.0, 0),
                      child: Icon(
                        LucideIcons.arrowRight,
                        size: 11,
                        color: _isHovered
                            ? color
                            : (widget.isDark ? Colors.white24 : Colors.black26),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
