import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../dashboard/premium_content_card.dart';

/// Employee Performance Summary Widget — Premium enterprise HRMS card.
/// Overall score with count-up animation, animated per-metric progress bars,
/// trend indicators, and compact bottom stat cards.
class EmployeePerformanceSummaryWidget extends StatefulWidget {
  const EmployeePerformanceSummaryWidget({super.key});

  @override
  State<EmployeePerformanceSummaryWidget> createState() =>
      _EmployeePerformanceSummaryWidgetState();
}

class _EmployeePerformanceSummaryWidgetState
    extends State<EmployeePerformanceSummaryWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;

  // Static data (remains SQLite/API ready — replace with provider values)
  static const double _overallScore = 0.94;
  static const int _overallPct = 94;

  static const _metrics = [
    _MetricData(
      label: 'Attendance',
      pct: 0.98,
      value: '98%',
      trend: '+2%',
      up: true,
      color: Color(0xFF10B981),
    ),
    _MetricData(
      label: 'Task Completion',
      pct: 0.92,
      value: '92%',
      trend: '+5%',
      up: true,
      color: Color(0xFF6366F1),
    ),
    _MetricData(
      label: 'Weekly Productivity',
      pct: 0.95,
      value: '95%',
      trend: '-1%',
      up: false,
      color: Color(0xFF8B5CF6),
    ),
  ];

  static const _stats = [
    _StatData(
      icon: LucideIcons.briefcase,
      label: 'Running Projects',
      value: '03 Active',
      accent: Color(0xFF6366F1),
    ),
    _StatData(
      icon: LucideIcons.star,
      label: 'Quality Rating',
      value: '4.9 / 5',
      accent: Color(0xFFF59E0B),
    ),
    _StatData(
      icon: LucideIcons.clock,
      label: 'Avg. Hours',
      value: '8h 20m',
      accent: Color(0xFF10B981),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      height: 320,
      child: PremiumContentCard(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ─────────────────────────────────────────────────
          PremiumCardHeader(
            icon: const Icon(
              LucideIcons.trendingUp,
              color: Color(0xFF10B981),
              size: 16,
            ),
            title: 'Performance Summary',
            iconBackgroundColor: const Color(
              0xFF10B981,
            ).withValues(alpha: 0.12),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF10B981), Color(0xFF34D399)],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.trophy, size: 10, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    'Excellent',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // ── Score + Metrics Row ────────────────────────────────────
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Overall Score Column
                _OverallScoreSection(
                  animCtrl: _animCtrl,
                  overallPct: _overallPct,
                  overallScore: _overallScore,
                  isDark: isDark,
                ),
                const SizedBox(width: 16),
                // Metrics Breakdown
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: _metrics
                        .map(
                          (m) => _MetricRow(
                            data: m,
                            isDark: isDark,
                            animCtrl: _animCtrl,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // ── Bottom Stat Cards ──────────────────────────────────────
          Row(
            children: _stats.expand((s) sync* {
              yield Expanded(
                child: _StatCard(data: s, isDark: isDark),
              );
              if (s != _stats.last) yield const SizedBox(width: 8);
            }).toList(),
          ),
        ],
      ),
      ),
    );
  }
}

// ─── Overall Score Section ───────────────────────────────────────────────────
class _OverallScoreSection extends StatelessWidget {
  final AnimationController animCtrl;
  final int overallPct;
  final double overallScore;
  final bool isDark;

  const _OverallScoreSection({
    required this.animCtrl,
    required this.overallPct,
    required this.overallScore,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Circular gauge
          SizedBox(
            width: 72,
            height: 72,
            child: AnimatedBuilder(
              animation: CurvedAnimation(
                parent: animCtrl,
                curve: Curves.easeOutCubic,
              ),
              builder: (context, _) {
                final animValue = animCtrl.value * overallScore;
                final displayPct = (animCtrl.value * overallPct).round();
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer track
                    CircularProgressIndicator(
                      value: animValue,
                      strokeWidth: 7,
                      strokeCap: StrokeCap.round,
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF10B981),
                      ),
                    ),
                    // Center text
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$displayPct%',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Score',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white38 : Colors.black38,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Overall',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : const Color(0xFF374151),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Performance',
            style: TextStyle(
              fontSize: 9,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Metric Data Model ───────────────────────────────────────────────────────
class _MetricData {
  final String label;
  final double pct;
  final String value;
  final String trend;
  final bool up;
  final Color color;

  const _MetricData({
    required this.label,
    required this.pct,
    required this.value,
    required this.trend,
    required this.up,
    required this.color,
  });
}

// ─── Metric Row ──────────────────────────────────────────────────────────────
class _MetricRow extends StatelessWidget {
  final _MetricData data;
  final bool isDark;
  final AnimationController animCtrl;

  const _MetricRow({
    required this.data,
    required this.isDark,
    required this.animCtrl,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              data.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            Row(
              children: [
                Text(
                  data.value,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: data.color,
                  ),
                ),
                const SizedBox(width: 5),
                // Trend chip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: data.up
                        ? const Color(0xFF10B981).withValues(alpha: 0.12)
                        : const Color(0xFFEF4444).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        data.up
                            ? LucideIcons.trendingUp
                            : LucideIcons.trendingDown,
                        size: 8,
                        color: data.up
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        data.trend,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: data.up
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Animated progress bar
        AnimatedBuilder(
          animation: CurvedAnimation(
            parent: animCtrl,
            curve: Curves.easeOutCubic,
          ),
          builder: (context, _) {
            return ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                height: 6,
                child: Stack(
                  children: [
                    Container(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.07)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                    FractionallySizedBox(
                      widthFactor: animCtrl.value * data.pct,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              data.color,
                              data.color.withValues(alpha: 0.7),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(5),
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
    );
  }
}

// ─── Stat Data Model ─────────────────────────────────────────────────────────
class _StatData {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  const _StatData({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });
}

// ─── Stat Card ───────────────────────────────────────────────────────────────
class _StatCard extends StatefulWidget {
  final _StatData data;
  final bool isDark;
  const _StatCard({required this.data, required this.isDark});

  @override
  State<_StatCard> createState() => _StatCardState();
}

class _StatCardState extends State<_StatCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final isDark = widget.isDark;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.basic,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _hovered
              ? d.accent.withValues(alpha: isDark ? 0.12 : 0.07)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.04)
                    : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _hovered
                ? d.accent.withValues(alpha: 0.3)
                : Colors.transparent,
            width: 1.1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: d.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(d.icon, size: 12, color: d.accent),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    d.label,
                    style: TextStyle(
                      fontSize: 9,
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    d.value,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
