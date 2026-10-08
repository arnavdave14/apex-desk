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
    final textColor = isDark ? Colors.white70 : const Color(0xFF334155);
    const accentColor = Color(0xFF6366F1);

    final dateLabel = DateFormat('MMM d, yyyy').format(selectedDate);

    final containerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final iconColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Previous Day Arrow (‹) ─────────────────────────────────────────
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
          Semantics(
            label: 'Select Date, currently $dateLabel',
            button: true,
            child: InkWell(
              onTap: () => _pickDate(context, ref, selectedDate),
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      LucideIcons.calendar,
                      size: 12,
                      color: isToday ? iconColor : accentColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      dateLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isToday ? textColor : accentColor,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Next Day Arrow (›) ─────────────────────────────────────────────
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

          // ── Snap back to 'Today' chip (Only shown when not today) ───────────
          if (!isToday) ...[
            const SizedBox(width: 3),
            Semantics(
              label: 'Return to Today',
              button: true,
              child: InkWell(
                onTap: () => ref.read(todayTasksProvider.notifier).changeDate(now),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.2 : 0.1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Today',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
          ],
        ],
      ),
    );
  }
}
