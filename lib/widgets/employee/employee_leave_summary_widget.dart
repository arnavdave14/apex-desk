import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import '../dashboard/premium_content_card.dart';
import '../dashboard/premium_list_row.dart';

/// Employee Leave Summary Widget — Premium enterprise HRMS card.
/// Displays Casual, Sick, and Earned leave with animated progress bars,
/// per-row hover micro-animations and a modern pending status chip.
class EmployeeLeaveSummaryWidget extends StatefulWidget {
  const EmployeeLeaveSummaryWidget({super.key});

  @override
  State<EmployeeLeaveSummaryWidget> createState() =>
      _EmployeeLeaveSummaryWidgetState();
}

class _EmployeeLeaveSummaryWidgetState extends State<EmployeeLeaveSummaryWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressCtrl;

  @override
  void initState() {
    super.initState();
    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _progressCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final leaveTypes = [
      _LeaveData(
        title: 'Casual Leave',
        icon: LucideIcons.coffee,
        used: 2,
        total: 8,
        color: const Color(0xFF3B82F6),
        gradStart: const Color(0xFF3B82F6),
        gradEnd: const Color(0xFF60A5FA),
      ),
      _LeaveData(
        title: 'Sick Leave',
        icon: LucideIcons.thermometer,
        used: 2,
        total: 7,
        color: const Color(0xFFEF4444),
        gradStart: const Color(0xFFEF4444),
        gradEnd: const Color(0xFFF87171),
      ),
      _LeaveData(
        title: 'Earned Leave',
        icon: LucideIcons.award,
        used: 9,
        total: 12,
        color: const Color(0xFF10B981),
        gradStart: const Color(0xFF10B981),
        gradEnd: const Color(0xFF34D399),
      ),
    ];

    return SizedBox(
      height: 320,
      child: PremiumContentCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ──────────────────────────────────────────────────
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.calendarOff,
              color: Color(0xFFF59E0B),
              size: 16,
            ),
            title: 'Leave Summary',
            iconBackgroundColor: const Color(
              0xFFF59E0B,
            ).withValues(alpha: 0.12),
            trailing: _ApplyLeaveButton(
              onPressed: () => context.go('/employee/leave'),
            ),
          ),
          const SizedBox(height: 14),

          // ── Leave Type Rows ─────────────────────────────────────────
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: leaveTypes
                  .map(
                    (lt) => _LeaveRow(
                      data: lt,
                      isDark: isDark,
                      progressCtrl: _progressCtrl,
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),

          // ── Pending Status Card ─────────────────────────────────────
          _PendingStatusCard(isDark: isDark),
        ],
      ),
      ),
    );
  }
}

// ─── Apply Leave Button ──────────────────────────────────────────────────────
class _ApplyLeaveButton extends StatefulWidget {
  final VoidCallback onPressed;
  const _ApplyLeaveButton({required this.onPressed});

  @override
  State<_ApplyLeaveButton> createState() => _ApplyLeaveButtonState();
}

class _ApplyLeaveButtonState extends State<_ApplyLeaveButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _hovered
                ? [const Color(0xFFF59E0B), const Color(0xFFFBBF24)]
                : [
                    const Color(0xFFF59E0B).withValues(alpha: 0.85),
                    const Color(0xFFFBBF24).withValues(alpha: 0.85),
                  ],
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(LucideIcons.plus, size: 12, color: Colors.white),
                  SizedBox(width: 5),
                  Text(
                    'Apply Leave',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.1,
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

// ─── Leave Data Model ────────────────────────────────────────────────────────
class _LeaveData {
  final String title;
  final IconData icon;
  final int used;
  final int total;
  final Color color;
  final Color gradStart;
  final Color gradEnd;

  const _LeaveData({
    required this.title,
    required this.icon,
    required this.used,
    required this.total,
    required this.color,
    required this.gradStart,
    required this.gradEnd,
  });

  int get remaining => total - used;
  double get fraction => remaining / total;
}

// ─── Leave Row with hover animation & animated progress bar ─────────────────
class _LeaveRow extends StatefulWidget {
  final _LeaveData data;
  final bool isDark;
  final AnimationController progressCtrl;

  const _LeaveRow({
    required this.data,
    required this.isDark,
    required this.progressCtrl,
  });

  @override
  State<_LeaveRow> createState() => _LeaveRowState();
}

class _LeaveRowState extends State<_LeaveRow> {
  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final isDark = widget.isDark;

    return PremiumListRow(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Column(
        children: [
          // Label row
          Row(
            children: [
              // Icon badge
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: d.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Icon(d.icon, size: 13, color: d.color),
              ),
              const SizedBox(width: 9),
              // Title
              Expanded(
                child: Text(
                  d.title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
              // Days badge
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: d.remaining.toDouble()),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: d.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${value.toInt()} / ${d.total} days',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: d.color,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 5),
          // Animated progress bar
          AnimatedBuilder(
            animation: CurvedAnimation(
              parent: widget.progressCtrl,
              curve: Curves.easeOutCubic,
            ),
            builder: (context, _) {
              final animatedValue = widget.progressCtrl.value * d.fraction;
              return ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 7,
                  child: Stack(
                    children: [
                      // Background track
                      Container(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.07)
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                      // Gradient fill
                      FractionallySizedBox(
                        widthFactor: animatedValue,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [d.gradStart, d.gradEnd],
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Pending Status Card ─────────────────────────────────────────────────────
class _PendingStatusCard extends StatelessWidget {
  final bool isDark;
  const _PendingStatusCard({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.1 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.clock3, size: 13, color: Color(0xFFF59E0B)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Leave Request Pending',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                Text(
                  '1 request awaiting approval',
                  style: TextStyle(
                    fontSize: 10,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Pending',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
