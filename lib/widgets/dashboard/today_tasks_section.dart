import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../models/today_task_model.dart';
import '../../theme/app_colors.dart';
import 'dialogs/add_today_task_dialog.dart';
import 'desktop_scroll_propagator.dart';
import '../tasks/task_date_navigator.dart';
import '../tasks/task_row_item.dart';

/// Refined Enterprise Admin Today's Tasks Card — Unified Architecture & UX
///
/// Features:
/// - Reuses canonical [TaskRowItem] and [TaskDateNavigator].
/// - Shared date-aware provider semantics with [todayTasksProvider] and [todayTasksSelectedDateProvider].
/// - Zero loud badges/pills (checkbox status, quiet 6px priority dot, subtle metadata).
/// - Lightweight text actions "+ Add Task" and "Workspace →" (no filled purple pills).
/// - Integrated completion progress bar with smooth fill animation.
/// - Bounded carry-over: maximum 3 overdue tasks displayed before "+X more overdue · Workspace".
/// - Excludes future task dates from today's execution list unless navigating to that date.
/// - Bounded, non-clipping scrollable viewport using [DesktopScrollPropagator].

enum TodayTaskTab {
  personal,
  assigned,
}

class TodayTasksSection extends ConsumerStatefulWidget {
  const TodayTasksSection({super.key});

  @override
  ConsumerState<TodayTasksSection> createState() => _TodayTasksSectionState();
}

class _TodayTasksSectionState extends ConsumerState<TodayTasksSection> {
  final _scrollController = ScrollController();
  TodayTaskTab _selectedTab = TodayTaskTab.personal;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rawTasks = ref.watch(todayTasksProvider);
    final isLoading = ref.watch(todayTasksLoadingProvider);
    final error = ref.watch(todayTasksErrorProvider);
    final selectedDate = ref.watch(todayTasksSelectedDateProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final impersonation = ref.watch(impersonationProvider);
    final currentUser = ref.watch(currentUserProvider).value;
    final isImpersonating = impersonation.isImpersonating;
    final effectiveUserId = isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : (currentUser?.employeeId ?? currentUser?.uid ?? '');
    final effectiveIsAdmin = !isImpersonating && (currentUser?.role ?? '').toUpperCase() == 'ADMIN';

    // ── Date Filtering & Semantics ───────────────────────────────────────────
    // Compare canonical task work/task date against selected date.
    // Same calendar date -> Show; Different calendar date -> Do not show.
    // Privacy Rule: An employee's personal task must never be shown to Admin.
    final validTasks = rawTasks.where((t) {
      if (t.taskDate != null) {
        final match = t.taskDate!.year == selectedDate.year &&
            t.taskDate!.month == selectedDate.month &&
            t.taskDate!.day == selectedDate.day;
        if (!match) return false;
      } else {
        final match = t.createdAt.year == selectedDate.year &&
            t.createdAt.month == selectedDate.month &&
            t.createdAt.day == selectedDate.day;
        if (!match) return false;
      }

      if (effectiveIsAdmin) {
        if (_selectedTab == TodayTaskTab.personal) {
          // Admin Personal Tasks: created by Admin for themselves
          if (!t.isPersonalTask) return false;
          if (t.taskType == 'Employee') return false;
          if (t.assignedAt != null) return false;

          // Privacy Rule: An employee's personal task must never be shown to Admin
          final isOtherPersonPersonal = (t.createdBy != null &&
                  t.createdBy!.isNotEmpty &&
                  t.createdBy != effectiveUserId) ||
              (t.assignedTo != null &&
                  t.assignedTo!.isNotEmpty &&
                  t.assignedTo != effectiveUserId);
          if (isOtherPersonPersonal) return false;
          return true;
        } else {
          // Admin Assigned Tasks: tasks assigned by Admin to employees
          if (t.isPersonalTask && t.assignedAt == null) return false;
          final isAssignedToEmployee = t.assignedTo != null &&
              t.assignedTo!.isNotEmpty &&
              t.assignedTo != effectiveUserId;
          if (!isAssignedToEmployee) return false;
          return true;
        }
      } else {
        // Employee context (or Admin viewing Employee)
        if (_selectedTab == TodayTaskTab.personal) {
          // Employee Personal Tasks: created by effective user for themselves
          if (!t.isPersonalTask) return false;
          if (effectiveUserId.isEmpty) return false;
          final isOwnPersonal = t.createdBy == effectiveUserId ||
              (t.assignedTo == effectiveUserId && t.assignedAt == null);
          return isOwnPersonal;
        } else {
          // Tasks assigned to that employee by Admin / authorized user
          if (t.isPersonalTask && t.assignedAt == null) return false;
          if (effectiveUserId.isEmpty) return false;
          return t.assignedTo == effectiveUserId;
        }
      }
    }).toList();

    final completedCount = validTasks.where((t) => t.isCompleted).length;
    final totalCount = validTasks.length;
    final progressPct = totalCount > 0 ? (completedCount / totalCount) : 0.0;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 380),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── 1. Header Tier ─────────────────────────────────────────────────
          _buildHeader(
            context: context,
            isDark: isDark,
            totalCount: totalCount,
            completedCount: completedCount,
            progressPct: progressPct,
            selectedTab: _selectedTab,
            onTabChanged: (tab) {
              if (_selectedTab != tab) {
                setState(() => _selectedTab = tab);
              }
            },
          ),

          const SizedBox(height: 10),

          // ── 2. Scrollable Tasks List Viewport ─────────────────────────────
          Flexible(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: KeyedSubtree(
                key: ValueKey('admin_tasks_${_selectedTab.name}_${selectedDate.year}_${selectedDate.month}_${selectedDate.day}'),
                child: _buildBody(
                  context: context,
                  tasks: validTasks,
                  selectedDate: selectedDate,
                  isLoading: isLoading,
                  error: error,
                  isDark: isDark,
                  selectedTab: _selectedTab,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Compact header combining Title, Date Navigation, Tabs, Actions, and Progress
  Widget _buildHeader({
    required BuildContext context,
    required bool isDark,
    required int totalCount,
    required int completedCount,
    required double progressPct,
    required TodayTaskTab selectedTab,
    required ValueChanged<TodayTaskTab> onTabChanged,
  }) {
    final titleColor = isDark ? Colors.white : const Color(0xFF1E293B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Row: Title on Left, Date Navigator + Add Task together on Right
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Title with accent icon
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.listTodo,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  "Today's Tasks",
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: titleColor,
                  ),
                ),
              ],
            ),

            const Spacer(),

            // Compact Date Navigator Capsule Pill (Left of Add Task)
            TaskDateNavigator(isDark: isDark),

            const SizedBox(width: 8),

            // Add Task Capsule Pill (Styled to match the Date Navigator!)
            InkWell(
              onTap: () => showAddTodayTaskDialog(context),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.plus,
                      size: 13,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Add Task',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Tabs Row: Personal Tasks | Assigned Tasks
        _buildTabRow(
          selectedTab: selectedTab,
          onTabChanged: onTabChanged,
          isDark: isDark,
        ),

        const SizedBox(height: 12),

        // Sub-Row: Integrated Progress Summary & 3px Track
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$completedCount of $totalCount completed',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            Text(
              '${(progressPct * 100).toInt()}%',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6366F1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: Container(
            height: 3,
            width: double.infinity,
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progressPct),
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: value.clamp(0.0, 1.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF10B981)],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Two text-based tabs: Personal Tasks & Assigned Tasks
  Widget _buildTabRow({
    required TodayTaskTab selectedTab,
    required ValueChanged<TodayTaskTab> onTabChanged,
    required bool isDark,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        TodayTaskTabButton(
          label: 'Personal Tasks',
          isSelected: selectedTab == TodayTaskTab.personal,
          isDark: isDark,
          onTap: () => onTabChanged(TodayTaskTab.personal),
        ),
        const SizedBox(width: 24),
        TodayTaskTabButton(
          label: 'Assigned Tasks',
          isSelected: selectedTab == TodayTaskTab.assigned,
          isDark: isDark,
          onTap: () => onTabChanged(TodayTaskTab.assigned),
        ),
      ],
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required List<TodayTask> tasks,
    required DateTime selectedDate,
    required bool isLoading,
    required String? error,
    required bool isDark,
    required TodayTaskTab selectedTab,
  }) {
    // ── A. Loading Skeleton ────────────────────────────────────────────────
    if (isLoading && tasks.isEmpty) {
      return const _AdminTaskSkeletonLoading();
    }

    // ── B. Error State ─────────────────────────────────────────────────────
    if (error != null && tasks.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              LucideIcons.alertCircle,
              size: 28,
              color: Colors.amber.shade600,
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => ref.read(todayTasksProvider.notifier).refresh(),
              icon: const Icon(LucideIcons.refreshCw, size: 11),
              label: const Text('Retry', style: TextStyle(fontSize: 11.5)),
            ),
          ],
        ),
      );
    }

    // ── C. Empty State ─────────────────────────────────────────────────────
    if (tasks.isEmpty) {
      final emptyMessage = selectedTab == TodayTaskTab.personal
          ? 'No personal tasks scheduled for this date.'
          : 'No assigned tasks scheduled for this date.';

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  LucideIcons.checkCircle2,
                  size: 22,
                  color: Color(0xFF10B981),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'All caught up for today!',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                emptyMessage,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.black45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── D. Clean Unified Tasks List ─────────────────────────────────────────
    return Stack(
      children: [
        DesktopScrollPropagator(
          childController: _scrollController,
          child: RawScrollbar(
            controller: _scrollController,
            thumbColor: isDark ? Colors.white24 : Colors.black26,
            radius: const Radius.circular(4),
            thickness: 2.5,
            child: ListView.builder(
              controller: _scrollController,
              shrinkWrap: true,
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              physics: const ClampingScrollPhysics(),
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final task = tasks[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: TaskRowItem(
                    key: ValueKey(task.id),
                    task: task,
                    isDark: isDark,
                  ),
                );
              },
            ),
          ),
        ),

        // Bottom gradient fade hint
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 12,
          child: IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    (isDark ? AppColors.cardDark : AppColors.cardLight)
                        .withValues(alpha: 0.0),
                    (isDark ? AppColors.cardDark : AppColors.cardLight),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Skeleton Loader ──────────────────────────────────────────────────────────
class _AdminTaskSkeletonLoading extends StatelessWidget {
  const _AdminTaskSkeletonLoading();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05);

    return Column(
      children: List.generate(4, (i) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            height: 38,
            decoration: BoxDecoration(
              color: baseColor,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }),
    );
  }
}

/// Text-only tab button with cubic-bezier center-outward underline animation and amber accent
class TodayTaskTabButton extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const TodayTaskTabButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<TodayTaskTabButton> createState() => _TodayTaskTabButtonState();
}

class _TodayTaskTabButtonState extends State<TodayTaskTabButton> {
  bool _isHovered = false;

  static const _cubicEase = Cubic(0.25, 0.8, 0.25, 1.0);
  static const _animDuration = Duration(milliseconds: 400);

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.isDark ? Colors.white : Colors.black;
    final underlineColor = widget.isDark ? Colors.white : Colors.black;
    final inactiveColor = widget.isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;

    final isHighlighted = widget.isSelected || _isHovered;
    final textColor = isHighlighted ? activeColor : inactiveColor;
    final isUnderlined = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (mounted && !_isHovered) {
          setState(() => _isHovered = true);
        }
      },
      onExit: (_) {
        if (mounted && _isHovered) {
          setState(() => _isHovered = false);
        }
      },
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: _animDuration,
                  curve: _cubicEase,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                  child: Text(widget.label),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 2,
                  child: TweenAnimationBuilder<double>(
                    duration: _animDuration,
                    curve: _cubicEase,
                    tween: Tween<double>(begin: 0.0, end: isUnderlined ? 1.0 : 0.0),
                    builder: (context, factor, _) {
                      if (factor <= 0.0) return const SizedBox.shrink();
                      return Align(
                        alignment: Alignment.center,
                        child: FractionallySizedBox(
                          widthFactor: factor.clamp(0.0, 1.0),
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: underlineColor,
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
        ),
      ),
    );
  }
}

