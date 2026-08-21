import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../utils/firebase_stub.dart';
import 'package:intl/intl.dart';

import '../../animations/hover_scale_wrapper.dart';
import '../../providers/profile_provider.dart';
import '../../screens/admin/admin_employees_screen.dart';

import '../../theme/app_colors.dart';

const _kPrimary = Color(0xFF7C5CFF);
const _kRadius = 24.0;

class AchievementsCard extends ConsumerWidget {
  final bool isDark;

  const AchievementsCard({super.key, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kBg = isDark ? const Color(0xFF0F172A) : AppColors.backgroundLight;
    final kCard = isDark ? const Color(0xFF1E293B) : AppColors.cardLight;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextSecondary = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;

    final profile = ref.watch(profileProvider);
    final employeeName = profile.name.isNotEmpty ? profile.name : 'Aarav Sharma';
    final employees = ref.watch(employeesProvider);

    // Find all matching employees to get their IDs
    final empList = employees
        .where(
          (e) =>
              e.name.trim().toLowerCase() == employeeName.trim().toLowerCase(),
        )
        .toList();
    final uids = empList.isNotEmpty
        ? empList.map((e) => e.id).toList()
        : ['EMP001', 'emp_001', 'mock_user_123', 'user_123', 'mock_employee_uid'];

    return Container(
      padding: const EdgeInsets.all(24),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Achievements',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: kTextPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: kBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kCardBorder.withValues(alpha: 0.3)),
                ),
                child: Text(
                  'View All',
                  style: TextStyle(
                    color: kTextSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          if (employeeName.isEmpty || uids.isEmpty)
            Center(
              child: Text(
                "Employee not found in database",
                style: TextStyle(color: kTextSecondary),
              ),
            )
          else
            StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('badges')
                  .where('userId', whereIn: uids)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      "Failed to load achievements",
                      style: TextStyle(color: kTextSecondary),
                    ),
                  );
                }

                var docs = snapshot.data?.docs ?? [];

                if (docs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Text(
                        "Keep up the great work to earn badges! 🏅",
                        style: TextStyle(color: kTextSecondary),
                      ),
                    ),
                  );
                }

                // Sort docs locally by dateAssigned descending
                docs = docs.toList()
                  ..sort((a, b) {
                    final dataA = a.data();
                    final dataB = b.data();
                    final tsA = dataA['dateAssigned'] as Timestamp?;
                    final tsB = dataB['dateAssigned'] as Timestamp?;
                    if (tsA == null && tsB == null) return 0;
                    if (tsA == null) return 1;
                    if (tsB == null) return -1;
                    return tsB.compareTo(tsA);
                  });

                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: docs.take(4).map((doc) {
                    final data = doc.data();
                    final iconId = data['iconId'] as String? ?? 'award';
                    final title = data['title'] as String? ?? 'Achievement';
                    final dateAssigned = data['dateAssigned'] as Timestamp?;
                    final dateStr = dateAssigned != null
                        ? DateFormat(
                            'MMM dd, yyyy',
                          ).format(dateAssigned.toDate())
                        : 'Recently';

                    return Expanded(
                      child: _buildBadge(
                        context,
                        _getIcon(iconId),
                        title,
                        dateStr,
                        _getColor(iconId),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
        ],
      ),
    );
  }

  IconData _getIcon(String iconName) {
    switch (iconName) {
      case 'star_performer':
        return LucideIcons.star;
      case 'team_player':
        return LucideIcons.users;
      case 'innovator':
        return LucideIcons.lightbulb;
      case 'early_bird':
        return LucideIcons.sunrise;
      default:
        return LucideIcons.medal;
    }
  }

  Color _getColor(String iconName) {
    switch (iconName) {
      case 'star_performer':
        return Colors.amber;
      case 'team_player':
        return Colors.blue;
      case 'innovator':
        return Colors.purple;
      case 'early_bird':
        return Colors.orange;
      default:
        return _kPrimary;
    }
  }

  Widget _buildBadge(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    Color color,
  ) {
    final kBg = isDark ? const Color(0xFF0F172A) : AppColors.backgroundLight;
    final kCardBorder = isDark ? const Color(0xFF334155) : Colors.grey.shade300;
    final kTextSecondary = isDark
        ? const Color(0xFF94A3B8)
        : AppColors.textSecondaryLight;
    final kTextPrimary = isDark ? Colors.white : AppColors.textPrimaryLight;

    return Tooltip(
      message: "$title\nEarned: $subtitle",
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: kBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kCardBorder),
      ),
      textStyle: TextStyle(color: kTextPrimary, fontSize: 12),
      child: HoverScaleWrapper(
        scaleOffset: 0.05,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: 0.2),
                    color.withValues(alpha: 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: color.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: kTextPrimary,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 10,
                color: kTextSecondary,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
