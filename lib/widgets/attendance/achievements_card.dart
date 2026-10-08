import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_colors.dart';

const _kPrimary = Color(0xFF7C5CFF);
const _kSuccess = Color(0xFF10B981);
const _kRadius = 24.0;

// ─── Badge Data Model ──────────────────────────────────────────────────────────
class _BadgeData {
  final String id;
  final IconData icon;
  final String title;
  final String description;
  final String criteria;
  final Color color;
  final bool unlocked;
  final String? earnedOn;

  const _BadgeData({
    required this.id,
    required this.icon,
    required this.title,
    required this.description,
    required this.criteria,
    required this.color,
    required this.unlocked,
    this.earnedOn,
  });
}

final _kAllBadges = <_BadgeData>[
  _BadgeData(
    id: 'punctuality_star',
    icon: LucideIcons.star,
    title: 'Punctuality Star',
    description: '15 consecutive days with zero late arrivals.',
    criteria: 'Punch in before shift start for 15 days in a row.',
    color: Colors.amber,
    unlocked: true,
    earnedOn: '1 Aug 2026',
  ),
  _BadgeData(
    id: 'early_bird',
    icon: LucideIcons.sunrise,
    title: 'Early Bird',
    description: 'First to punch in for 5 consecutive mornings.',
    criteria: 'Arrive before 9:00 AM for 5 days straight.',
    color: Colors.orange,
    unlocked: true,
    earnedOn: '10 Jul 2026',
  ),
  _BadgeData(
    id: 'perfect_month',
    icon: LucideIcons.medal,
    title: 'Perfect Month',
    description: '100% attendance recorded throughout July 2026.',
    criteria: 'Zero absences or unapproved leaves in a calendar month.',
    color: _kSuccess,
    unlocked: true,
    earnedOn: '31 Jul 2026',
  ),
  _BadgeData(
    id: 'sprint_champion',
    icon: LucideIcons.zap,
    title: 'Sprint Champion',
    description: 'Logged 45+ effective hours during Sprint 14.',
    criteria: 'Log 45+ productive hours in a single sprint.',
    color: _kPrimary,
    unlocked: true,
    earnedOn: '25 Jul 2026',
  ),
  _BadgeData(
    id: 'streak_master',
    icon: LucideIcons.flame,
    title: 'Streak Master',
    description: '30 continuous days without missing a punch.',
    criteria: 'Complete a 30-day attendance streak.',
    color: Colors.deepOrange,
    unlocked: false,
  ),
  _BadgeData(
    id: 'punctuality_pro',
    icon: LucideIcons.shieldCheck,
    title: 'Punctuality Pro',
    description: 'Zero late arrivals across an entire quarter.',
    criteria: 'No late punch-ins for 3 consecutive months.',
    color: Colors.blue,
    unlocked: false,
  ),
  _BadgeData(
    id: 'team_player',
    icon: LucideIcons.users,
    title: 'Team Player',
    description: 'Received a peer-nominated recognition award.',
    criteria: 'Be nominated by a peer or manager.',
    color: Colors.teal,
    unlocked: false,
  ),
  _BadgeData(
    id: 'innovator',
    icon: LucideIcons.lightbulb,
    title: 'Innovator',
    description: 'Submitted a process improvement suggestion.',
    criteria: 'Submit at least 1 approved improvement idea.',
    color: Colors.purple,
    unlocked: false,
  ),
];

// ─── Achievements Card Widget ──────────────────────────────────────────────────
class AchievementsCard extends ConsumerWidget {
  final bool isDark;

  const AchievementsCard({super.key, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = isDark ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;

    final unlockedBadges = _kAllBadges.where((b) => b.unlocked).toList();
    final totalBadges = _kAllBadges.length;
    final previewBadges = unlockedBadges.take(3).toList();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => _showBadgesModal(context),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(_kRadius),
            border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header Row ──
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kCardBorder.withValues(alpha: 0.4)),
                    ),
                    child: Icon(
                      LucideIcons.trophy,
                      color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ACHIEVEMENTS',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: kTextSecondary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Employee Badges',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: kTextPrimary,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View All (${unlockedBadges.length}) →',
                          style: TextStyle(
                            fontSize: 11,
                            color: kTextSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── Badge Preview + Progress ──
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Preview badges
                        ...previewBadges.map(
                          (b) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Tooltip(
                              message: b.title,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF334155).withValues(alpha: 0.4) : Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: kCardBorder.withValues(alpha: 0.4), width: 1.2),
                                ),
                                child: Icon(
                                  b.icon,
                                  color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
                                  size: 15,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (unlockedBadges.length > 3)
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.06)
                                  : Colors.grey.shade200,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '+${unlockedBadges.length - 3}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white70 : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          '${unlockedBadges.length}/$totalBadges',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: kTextPrimary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: unlockedBadges.length / totalBadges,
                        minHeight: 4,
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.grey.shade200,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isDark ? const Color(0xFF94A3B8) : const Color(0xFF334155),
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      '${unlockedBadges.length} of $totalBadges badges earned • ${totalBadges - unlockedBadges.length} locked',
                      style: TextStyle(
                        fontSize: 11,
                        color: kTextSecondary,
                        fontWeight: FontWeight.w500,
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

  // ─── Badges Showcase Modal ────────────────────────────────────────────────────
  void _showBadgesModal(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final kCard = isDarkMode ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDarkMode ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextPrimary = isDarkMode ? Colors.white : AppColors.textPrimaryLight;
    final kTextSecondary = isDarkMode ? const Color(0xFF94A3B8) : AppColors.textSecondaryLight;

    final unlocked = _kAllBadges.where((b) => b.unlocked).toList();
    final locked = _kAllBadges.where((b) => !b.unlocked).toList();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: kCardBorder.withValues(alpha: 0.5)),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 660),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDarkMode ? const Color(0xFF334155).withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kCardBorder.withValues(alpha: 0.5)),
                      ),
                      child: Icon(
                        LucideIcons.trophy,
                        color: isDarkMode ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Achievements & Badges',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: kTextPrimary,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${unlocked.length} earned • ${locked.length} locked',
                            style: TextStyle(fontSize: 12, color: kTextSecondary, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(LucideIcons.x, size: 18, color: kTextSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Progress summary
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: isDarkMode ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDarkMode ? Colors.white.withValues(alpha: 0.06) : Colors.grey.shade200,
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${unlocked.length} / ${_kAllBadges.length} Badges Unlocked',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: kTextPrimary,
                            ),
                          ),
                          Text(
                            '${(unlocked.length / _kAllBadges.length * 100).round()}% Complete',
                            style: TextStyle(fontSize: 12, color: kTextSecondary, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: unlocked.length / _kAllBadges.length,
                          minHeight: 6,
                          backgroundColor: isDarkMode ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isDarkMode ? const Color(0xFF94A3B8) : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Earned badges
                        Text(
                          '🏅  Earned Badges',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: kTextSecondary,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...unlocked.map((b) => _buildBadgeTile(b, true, kCard, kCardBorder, kTextPrimary, kTextSecondary, isDarkMode)),
                        const SizedBox(height: 20),
                        // Locked badges
                        Text(
                          '🔒  Locked Badges',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: kTextSecondary,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...locked.map((b) => _buildBadgeTile(b, false, kCard, kCardBorder, kTextPrimary, kTextSecondary, isDarkMode)),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text('Close', style: TextStyle(color: kTextSecondary, fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadgeTile(
    _BadgeData badge,
    bool isUnlocked,
    Color kCard,
    Color kCardBorder,
    Color kTextPrimary,
    Color kTextSecondary,
    bool isDarkMode,
  ) {
    final color = isUnlocked ? badge.color : kTextSecondary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isUnlocked
              ? badge.color.withValues(alpha: 0.05)
              : (isDarkMode ? Colors.white.withValues(alpha: 0.02) : Colors.grey.shade50),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isUnlocked
                ? badge.color.withValues(alpha: 0.2)
                : kCardBorder.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: isUnlocked ? 0.14 : 0.06),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: isUnlocked ? 0.35 : 0.15), width: 1.5),
              ),
              child: Icon(
                isUnlocked ? badge.icon : LucideIcons.lock,
                color: color.withValues(alpha: isUnlocked ? 1 : 0.5),
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isUnlocked ? kTextPrimary : kTextSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isUnlocked ? badge.description : 'Unlock: ${badge.criteria}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: kTextSecondary,
                      height: 1.4,
                      fontStyle: isUnlocked ? FontStyle.normal : FontStyle.italic,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (isUnlocked && badge.earnedOn != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: badge.color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badge.earnedOn!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: badge.color,
                  ),
                ),
              )
            else if (!isUnlocked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: kTextSecondary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Locked',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: kTextSecondary.withValues(alpha: 0.6),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
