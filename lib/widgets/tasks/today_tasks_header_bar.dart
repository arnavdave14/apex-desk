import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'task_date_navigator.dart';

/// Responsive shared header row for Admin & Employee Today's Tasks cards.
/// Keeps the single-row desktop layout when space allows and wraps cleanly on
/// narrower viewports without RenderFlex horizontal overflows.
class TodayTasksHeaderBar extends StatelessWidget {
  final bool isDark;
  final VoidCallback onAddTask;
  final bool filledAddButton;

  const TodayTasksHeaderBar({
    super.key,
    required this.isDark,
    required this.onAddTask,
    this.filledAddButton = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : const Color(0xFF1E293B);

    return SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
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
                "Today's Rocks",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: titleColor,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TaskDateNavigator(isDark: isDark),
              const SizedBox(width: 8),
              InkWell(
                onTap: onAddTask,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5.5,
                  ),
                  decoration: BoxDecoration(
                    color: filledAddButton
                        ? (isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: filledAddButton
                          ? (isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0))
                          : (isDark ? Colors.white70 : const Color(0xFF475569)),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.plus,
                        size: 13,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Add Rock',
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
        ],
      ),
    );
  }
}

