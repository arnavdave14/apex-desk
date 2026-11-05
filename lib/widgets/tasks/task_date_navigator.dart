import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../providers/today_tasks_provider.dart';

/// Clean, minimal date navigator for Today's Tasks headers.
///
/// Visual Language:
/// Today's Tasks   ‹  Sep 19, 2026  ›   [Today]
///
/// - Uses simple left/right chevron buttons and formatted date text (MMM d, yyyy).
/// - No heavy enclosing segmented container, no vertical divider.
/// - Shows [Today] button only when viewing a date other than the current day.
/// - Tapping the date label opens a lightweight calendar jump picker.
class TaskDateNavigator extends ConsumerWidget {
  final bool isDark;

  const TaskDateNavigator({
    super.key,
    required this.isDark,
  });

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _pickDate(BuildContext context, WidgetRef ref, DateTime currentDate) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF6366F1),
              brightness: isDark ? Brightness.dark : Brightness.light,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (picked != null && !_isSameDay(picked, currentDate)) {
      ref.read(todayTasksProvider.notifier).changeDate(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(todayTasksSelectedDateProvider);
    final now = DateTime.now();
    final isToday = _isSameDay(selectedDate, now);

    final dateLabel = DateFormat('MMM d, yyyy').format(selectedDate);

    final containerBg = Colors.transparent;
    final borderColor = isDark ? Colors.white70 : const Color(0xFF475569);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final iconColor = isDark ? Colors.white70 : const Color(0xFF475569);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // ── Snap back to 'Today' chip on the LEFT (Only shown when not today) ──
        if (!isToday) ...[
          Semantics(
            label: 'Return to Today',
            button: true,
            child: InkWell(
              onTap: () => ref.read(todayTasksProvider.notifier).changeDate(now),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
                decoration: BoxDecoration(
                  color: containerBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],

        // ── Fixed-Width Date Capsule Pill (Never changes size or jitters) ──
        Container(
          width: 144,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          decoration: BoxDecoration(
            color: containerBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Previous Day Arrow (‹) ──
              Semantics(
                label: 'Previous Day',
                button: true,
                child: InkWell(
                  onTap: () {
                    ref
                        .read(todayTasksProvider.notifier)
                        .changeDate(selectedDate.subtract(const Duration(days: 1)));
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronLeft,
                      size: 13,
                      color: iconColor,
                    ),
                  ),
                ),
              ),

              // ── Date Text Label with Calendar Icon (Tappable for DatePicker) ──
              Expanded(
                child: Semantics(
                  label: 'Select Date, currently $dateLabel',
                  button: true,
                  child: InkWell(
                    onTap: () => _pickDate(context, ref, selectedDate),
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.calendar,
                            size: 12,
                            color: iconColor,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              dateLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                                letterSpacing: -0.1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ── Next Day Arrow (›) ──
              Semantics(
                label: 'Next Day',
                button: true,
                child: InkWell(
                  onTap: () {
                    ref
                        .read(todayTasksProvider.notifier)
                        .changeDate(selectedDate.add(const Duration(days: 1)));
                  },
                  borderRadius: BorderRadius.circular(999),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      LucideIcons.chevronRight,
                      size: 13,
                      color: iconColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
