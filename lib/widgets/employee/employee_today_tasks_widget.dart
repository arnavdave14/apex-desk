import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/auth_provider.dart';
import '../../providers/impersonation_provider.dart';
import '../../providers/today_tasks_provider.dart';
import '../../models/today_task_model.dart';
import '../../theme/app_colors.dart';
import '../dashboard/desktop_scroll_propagator.dart';
import '../dashboard/dialogs/add_today_task_dialog.dart';
import '../dashboard/today_tasks_section.dart' show TodayTaskTab, TodayTaskTabButton;
import '../tasks/task_date_navigator.dart';
import '../tasks/task_row_item.dart';
import '../tasks/today_tasks_header_bar.dart';

/// Refined Enterprise Employee Today's Tasks Card — Visual & Architecture Upgrade
///
/// Phase 5 Implementation:
/// - Compact Execution Command Center.
/// - Canonical [TaskRowItem] and [TaskDateNavigator] integration.
/// - Zero loud badges/pills (checkbox is primary status control, subtle 6px priority dot).
/// - Lightweight text action "+ Add Task" and "Workspace →" (no filled button).
/// - Integrated completion progress bar with smooth 350ms fill.
/// - Bounded carry-over: maximum 3 overdue tasks displayed before "+X more overdue · Workspace".
/// - Responsive layout (desktop, tablet, mobile) with safe scroll viewport and bottom fade.
class EmployeeTodayTasksWidget extends ConsumerStatefulWidget {
  const EmployeeTodayTasksWidget({super.key});

  @override
  ConsumerState<EmployeeTodayTasksWidget> createState() =>
      _EmployeeTodayTasksWidgetState();
}

class _EmployeeTodayTasksWidgetState
    extends ConsumerState<EmployeeTodayTasksWidget>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  TodayTaskTab _selectedTab = TodayTaskTab.personal;
  late final AnimationController _cardAnimCtrl;
  late final Animation<double> _cardFadeAnim;
  late final Animation<Offset> _cardSlideAnim;

  @override
  void initState() {
    super.initState();
    _cardAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _cardFadeAnim = CurvedAnimation(
      parent: _cardAnimCtrl,
      curve: Curves.easeOutCubic,
    );
    _cardSlideAnim = Tween<Offset>(
      begin: const Offset(0, 0.02),
      end: Offset.zero,
    ).animate(_cardFadeAnim);

    _cardAnimCtrl.forward();
  }

  @override
  void dispose() {
    _cardAnimCtrl.dispose();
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
    final currentEmployeeId = isImpersonating
        ? (impersonation.impersonatedEmployeeId ?? '')
        : (currentUser?.employeeId ?? currentUser?.uid ?? '');

    // Strict canonical task work date matching and identity scoping
    // Privacy Rule: Personal tasks are strictly private to their creator.
    // An employee must NEVER see Admin's personal tasks or other employees' personal tasks.
    final tasks = rawTasks.where((t) {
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

      if (_selectedTab == TodayTaskTab.personal) {
        // Only show personal task if it belongs to this employee
        if (!t.isPersonalTask) return false;
        if (currentEmployeeId.isEmpty) return false;
        final isOwnPersonal = t.createdBy == currentEmployeeId ||
            (t.assignedTo == currentEmployeeId && t.assignedAt == null);
        return isOwnPersonal;
      } else {
        // Delegated task: only show if assigned to this employee
        if (t.isPersonalTask && t.assignedAt == null) return false;
        if (currentEmployeeId.isEmpty) return false;
        return t.assignedTo == currentEmployeeId;
      }
    }).toList();

    final completedCount = tasks.where((t) => t.isCompleted).length;
    final totalCount = tasks.length;
    final progressPct = totalCount > 0 ? (completedCount / totalCount) : 0.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        return FadeTransition(
          opacity: _cardFadeAnim,
          child: SlideTransition(
            position: _cardSlideAnim,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: double.infinity,
                  height: 380, // Fixed 380px height for 0, 1, 2, 5, 10+ tasks
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF10172A).withValues(alpha: 0.78)
                        : Colors.white.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.white.withValues(alpha: 0.90),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.05),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── 1. Header Tier ───────────────────────────────────────
                      _buildHeader(
                        context: context,
                        isDark: isDark,
                        isMobile: isMobile,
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

                      // ── 2. Scrollable Tasks List Viewport ───────────────────
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          switchInCurve: Curves.easeOut,
                          switchOutCurve: Curves.easeIn,
                          child: KeyedSubtree(
                            key: ValueKey('emp_tasks_${_selectedTab.name}_${selectedDate.year}_${selectedDate.month}_${selectedDate.day}'),
                            child: _buildBody(
                              context: context,
                              tasks: tasks,
                              selectedDate: selectedDate,
                              isLoading: isLoading,
                              error: error,
                              isDark: isDark,
                              isMobile: isMobile,
                              selectedTab: _selectedTab,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Compact header combining Title, Date Navigation, Tabs, and Progress
  Widget _buildHeader({
    required BuildContext context,
    required bool isDark,
    required bool isMobile,
    required int totalCount,
    required int completedCount,
    required double progressPct,
    required TodayTaskTab selectedTab,
    required ValueChanged<TodayTaskTab> onTabChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TodayTasksHeaderBar(
          isDark: isDark,
          filledAddButton: true,
          onAddTask: () => showAddTodayTaskDialog(context, isEmployeeMode: true),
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
          label: 'Personal Rocks',
          isSelected: selectedTab == TodayTaskTab.personal,
          isDark: isDark,
          onTap: () => onTabChanged(TodayTaskTab.personal),
        ),
        const SizedBox(width: 24),
        TodayTaskTabButton(
          label: 'Assigned Rocks',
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
    required bool isMobile,
    required TodayTaskTab selectedTab,
  }) {
    // ── A. Loading Skeleton ────────────────────────────────────────────────
    if (isLoading && tasks.isEmpty) {
      return const _TaskSkeletonLoading();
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
          ? 'No personal rocks scheduled for this date. Add one to focus your day.'
          : 'No assigned rocks scheduled for this date from project leads.';

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF10B981).withValues(alpha: isDark ? 0.25 : 0.15),
                      const Color(0xFF059669).withValues(alpha: isDark ? 0.12 : 0.06),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.40 : 0.25),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  LucideIcons.checkCircle2,
                  size: 26,
                  color: Color(0xFF10B981),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'All caught up for today!',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                emptyMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white38 : Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => showAddTodayTaskDialog(context, isEmployeeMode: true),
                icon: const Icon(LucideIcons.plus, size: 14),
                label: const Text(
                  "Create Today's Rock",
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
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
              shrinkWrap: false,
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
                    isMobile: isMobile,
                    isEmployeeView: true,
                  ),
                );
              },
            ),
          ),
        ),

        // Subtle gradient fade at the bottom to indicate more items without bisecting
        if (tasks.length > 4)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 16,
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

/// Lightweight Skeleton Loading Placeholder
class _TaskSkeletonLoading extends StatelessWidget {
  const _TaskSkeletonLoading();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04);

    return Column(
      children: List.generate(
        4,
        (index) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            height: 38,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }
}
