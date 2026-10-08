import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../models/activity_log_model.dart';
import '../../../providers/activity_log_provider.dart';
import '../../../utils/activity_log_utils.dart';
import '../desktop_scroll_propagator.dart';
import '../../common/apex_action_menu.dart';

/// Opens the dedicated Full Activity History dialog with date range & category filters
Future<void> showFullActivityHistoryDialog(
  BuildContext context, {
  required bool isAdmin,
}) async {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondaryAnimation) {
      return _FullActivityHistoryDialogContent(isAdmin: isAdmin);
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _FullActivityHistoryDialogContent extends ConsumerStatefulWidget {
  final bool isAdmin;

  const _FullActivityHistoryDialogContent({required this.isAdmin});

  @override
  ConsumerState<_FullActivityHistoryDialogContent> createState() =>
      _FullActivityHistoryDialogContentState();
}

class _FullActivityHistoryDialogContentState
    extends ConsumerState<_FullActivityHistoryDialogContent> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();

  String _selectedCategory = 'All';
  String _selectedDateRange = 'All Time';
  bool _newestFirst = true;

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<ActivityLogModel> _applyFilters(List<ActivityLogModel> allLogs) {
    var result = allLogs.where((log) {
      // 1. Category filter
      if (!matchesActivityFilter(log, _selectedCategory)) {
        return false;
      }

      // 2. Search query filter
      final q = _searchController.text.trim().toLowerCase();
      if (q.isNotEmpty) {
        final matchesDesc = log.description.toLowerCase().contains(q);
        final matchesModule = log.module.toLowerCase().contains(q);
        final matchesPerf = log.performedBy.toLowerCase().contains(q);
        if (!matchesDesc && !matchesModule && !matchesPerf) {
          return false;
        }
      }

      // 3. Date Range filter
      final now = DateTime.now();
      switch (_selectedDateRange) {
        case 'Today':
          final isToday = log.timestamp.year == now.year &&
              log.timestamp.month == now.month &&
              log.timestamp.day == now.day;
          if (!isToday) return false;
          break;
        case 'Last 7 Days':
          final sevenDaysAgo = now.subtract(const Duration(days: 7));
          if (log.timestamp.isBefore(sevenDaysAgo)) return false;
          break;
        case 'Last 30 Days':
          final thirtyDaysAgo = now.subtract(const Duration(days: 30));
          if (log.timestamp.isBefore(thirtyDaysAgo)) return false;
          break;
        case 'All Time':
        default:
          break;
      }

      return true;
    }).toList();

    // Sort
    result.sort((a, b) {
      return _newestFirst
          ? b.timestamp.compareTo(a.timestamp)
          : a.timestamp.compareTo(b.timestamp);
    });

    return result;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allLogs = ref.watch(activityLogProvider);
    final filteredLogs = _applyFilters(allLogs);

    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 760,
          height: 680,
          margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Header Bar ───────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 20, 16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        LucideIcons.activity,
                        color: Color(0xFF3B82F6),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Activity History",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.isAdmin
                                ? "Company-level operational audit stream"
                                : "Your personal activity & project history",
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white60 : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20),
                      color: isDark ? Colors.white70 : const Color(0xFF64748B),
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                      splashRadius: 20,
                    ),
                  ],
                ),
              ),

              const Divider(height: 1, thickness: 1),

              // ── Filters & Search Control Bar ────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
                child: Column(
                  children: [
                    // Search Bar + Date Range + Sort Toggle
                    Row(
                      children: [
                        // Search box
                        Expanded(
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.search,
                                  size: 15,
                                  color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: _searchController,
                                    onChanged: (_) => setState(() {}),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                                    ),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(vertical: 9),
                                      hintText: "Search activities or persons...",
                                      hintStyle: TextStyle(
                                        fontSize: 12.5,
                                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                                      ),
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      filled: false,
                                    ),
                                  ),
                                ),
                                if (_searchController.text.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      _searchController.clear();
                                      setState(() {});
                                    },
                                    child: Icon(
                                      LucideIcons.xCircle,
                                      size: 15,
                                      color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Date Range Popup (Opens underneath, sleek rounded design)
                        _buildDateRangePopup(context, isDark),
                        const SizedBox(width: 10),

                        // Sort Order Toggle (Newest vs Oldest)
                        InkWell(
                          onTap: () => setState(() => _newestFirst = !_newestFirst),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _newestFirst
                                      ? LucideIcons.arrowDownNarrowWide
                                      : LucideIcons.arrowUpNarrowWide,
                                  size: 14,
                                  color: const Color(0xFF3B82F6),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _newestFirst ? "Newest" : "Oldest",
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.white70 : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Category Filter Pills
                    Row(
                      children: [
                        _buildCategoryPill('All'),
                        const SizedBox(width: 8),
                        _buildCategoryPill('Tasks'),
                        const SizedBox(width: 8),
                        _buildCategoryPill('Projects'),
                        const SizedBox(width: 8),
                        _buildCategoryPill('Leaves'),
                        const SizedBox(width: 8),
                        _buildCategoryPill('Attendance'),
                        const SizedBox(width: 8),
                        _buildCategoryPill('Documents'),
                        const Spacer(),
                        Text(
                          "Total: ${filteredLogs.length}",
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white54 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Divider(height: 1, thickness: 1),

              // ── Activity History List ────────────────────────────────────
              Expanded(
                child: filteredLogs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.inbox,
                              size: 36,
                              color: isDark ? Colors.white24 : Colors.black26,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              "No activity logs found.",
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.white60 : const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              "Try adjusting your search or filter options.",
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      )
                    : DesktopScrollPropagator(
                        childController: _scrollController,
                        child: RawScrollbar(
                          controller: _scrollController,
                          thumbColor: isDark ? Colors.white24 : Colors.black26,
                          radius: const Radius.circular(4),
                          thickness: 4,
                          child: ListView.separated(
                            controller: _scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 16,
                            ),
                            physics: const ClampingScrollPhysics(),
                            itemCount: filteredLogs.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final log = filteredLogs[index];
                              return _HistoryDialogRow(
                                log: log,
                                isDark: isDark,
                                isAdmin: widget.isAdmin,
                              );
                            },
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

  Widget _buildCategoryPill(String category) {
    final isSelected = _selectedCategory == category;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: () => setState(() => _selectedCategory = category),
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF3B82F6).withValues(alpha: isDark ? 0.20 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF3B82F6).withValues(alpha: 0.40)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Text(
          category,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? const Color(0xFF3B82F6)
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }

  Widget _buildDateRangePopup(BuildContext context, bool isDark) {
    const options = ['All Time', 'Today', 'Last 7 Days', 'Last 30 Days'];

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
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.calendar,
                size: 14,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
              const SizedBox(width: 8),
              Text(
                _selectedDateRange,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronDown,
                size: 14,
                color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
        onSelected: (val) {
          setState(() => _selectedDateRange = val);
        },
        itemBuilder: (context) {
          return options.map((opt) {
            final isSelected = _selectedDateRange == opt;
            return PopupMenuItem<String>(
              value: opt,
              height: 36,
              padding: EdgeInsets.zero,
              child: _DateRangeMenuItem(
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
}

class _DateRangeMenuItem extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;

  const _DateRangeMenuItem({
    required this.label,
    required this.isSelected,
    required this.isDark,
  });

  @override
  State<_DateRangeMenuItem> createState() => _DateRangeMenuItemState();
}

class _DateRangeMenuItemState extends State<_DateRangeMenuItem> {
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

class _HistoryDialogRow extends StatefulWidget {
  final ActivityLogModel log;
  final bool isDark;
  final bool isAdmin;

  const _HistoryDialogRow({
    required this.log,
    required this.isDark,
    required this.isAdmin,
  });

  @override
  State<_HistoryDialogRow> createState() => _HistoryDialogRowState();
}

class _HistoryDialogRowState extends State<_HistoryDialogRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final icon = getIconForLog(widget.log);
    final color = getColorForLog(widget.log);
    final categoryName = getCategoryDisplayName(widget.log);
    final timeStr = formatActivityTimestamp(widget.log.timestamp);
    final exactDateStr = DateFormat('dd MMM yyyy, hh:mm:ss a').format(widget.log.timestamp);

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
          Navigator.of(context).pop();
          navigateToActivityEntity(
            context,
            widget.log,
            isAdmin: widget.isAdmin,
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
              const SizedBox(width: 14),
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          categoryName,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: widget.isDark
                                ? Colors.white60
                                : const Color(0xFF64748B),
                          ),
                        ),
                        if (widget.log.performedBy.isNotEmpty &&
                            widget.log.performedBy.toLowerCase() != 'system') ...[
                          Text(
                            " • By ${widget.log.performedBy}",
                            style: TextStyle(
                              fontSize: 11.5,
                              color: widget.isDark
                                  ? Colors.white38
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Tooltip(
                message: exactDateStr,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                          fontWeight: _isHovered ? FontWeight.w700 : FontWeight.w500,
                          color: _isHovered
                              ? color
                              : (widget.isDark ? Colors.white54 : const Color(0xFF64748B)),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        LucideIcons.arrowRight,
                        size: 12,
                        color: _isHovered
                            ? color
                            : (widget.isDark ? Colors.white24 : Colors.black26),
                      ),
                    ],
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
