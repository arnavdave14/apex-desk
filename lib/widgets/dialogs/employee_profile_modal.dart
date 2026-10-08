import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/user_model.dart';
import '../../services/api_config.dart';

class EmployeeProfileModal extends StatelessWidget {
  final UserModel user;

  const EmployeeProfileModal({
    super.key,
    required this.user,
  });

  static const Color _kAccent = Color(0xFF6366F1);

  String _formatDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '—';
    final dt = DateTime.tryParse(raw.trim());
    if (dt != null) {
      return DateFormat('dd MMM yyyy').format(dt);
    }
    return raw.trim();
  }

  Future<void> _launchUrl(String? urlStr) async {
    if (urlStr == null || urlStr.trim().isEmpty) return;
    var raw = urlStr.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Color _getAvatarColor(String name) {
    final colors = [
      const Color(0xFF6366F1),
      const Color(0xFF8B5CF6),
      const Color(0xFFEC4899),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFF3B82F6),
      const Color(0xFF06B6D4),
    ];
    if (name.isEmpty) return colors[0];
    return colors[name.codeUnits.reduce((a, b) => a + b) % colors.length];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgCard = isDark ? const Color(0xFF1E293B) : Colors.white;
    final leftBg = isDark
        ? const Color(0xFF0F172A).withValues(alpha: 0.5)
        : const Color(0xFFF8FAFC);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderCol =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final avatarBg = _getAvatarColor(user.name);
    final displaySkills = user.skills;
    final String resolvedEmpId = (user.employeeId != null &&
            user.employeeId!.trim().isNotEmpty &&
            user.employeeId!.trim() != '—')
        ? user.employeeId!.trim()
        : (user.uid.isNotEmpty
            ? (user.uid.toUpperCase().startsWith('EMP')
                ? user.uid
                : 'EMP-')
            : '—');

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        width: 760,
        constraints: const BoxConstraints(maxHeight: 560),
        decoration: BoxDecoration(
          color: bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderCol),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: isDark ? 0.4 : 0.08,
              ),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ==========================================
                // LEFT SIDE (42% Width): Image 4 Layout
                // ==========================================
                Expanded(
                  flex: 42,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 32),
                    decoration: BoxDecoration(
                      color: leftBg,
                      border: Border(right: BorderSide(color: borderCol)),
                    ),
                    child: LayoutBuilder(
                      builder: (context, leftConstraints) {
                        return SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                                minHeight: leftConstraints.maxHeight),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                          // Large Avatar with Green Active Dot
                          Center(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                ClipOval(
                                  child: (user.profileImageUrl != null &&
                                          user.profileImageUrl!.trim().isNotEmpty)
                                      ? Image.network(
                                          user.profileImageUrl!.startsWith('http')
                                              ? user.profileImageUrl!
                                              : '${ApiConfig.baseUrl}${user.profileImageUrl!}',
                                          width: 104,
                                          height: 104,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (context, error, stackTrace) =>
                                                  Container(
                                            width: 104,
                                            height: 104,
                                            color: avatarBg,
                                            alignment: Alignment.center,
                                            child: Text(
                                              user.initial,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 38,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          loadingBuilder:
                                              (context, child, loadingProgress) {
                                            if (loadingProgress == null) {
                                              return child;
                                            }
                                            return Container(
                                              width: 104,
                                              height: 104,
                                              color: avatarBg,
                                              alignment: Alignment.center,
                                              child: Text(
                                                user.initial,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 38,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            );
                                          },
                                        )
                                      : Container(
                                          width: 104,
                                          height: 104,
                                          color: avatarBg,
                                          alignment: Alignment.center,
                                          child: Text(
                                            user.initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 38,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                ),
                                Positioned(
                                  bottom: 4,
                                  right: 4,
                                  child: Container(
                                    width: 16,
                                    height: 16,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      shape: BoxShape.circle,
                                      border:
                                          Border.all(color: bgCard, width: 2.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Full Name
                          Text(
                            user.name.isNotEmpty ? user.name : '—',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          if (user.designation?.trim().isNotEmpty == true || user.role.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              user.designation?.trim().isNotEmpty == true
                                  ? user.designation!.trim()
                                  : user.role,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _kAccent,
                              ),
                            ),
                          ],
                          if (user.department?.trim().isNotEmpty == true) ...[
                            const SizedBox(height: 4),
                            Text(
                              user.department!.trim(),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),

                          // Status Badge
                          Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 5),
                              decoration: BoxDecoration(
                                color: (user.status?.toLowerCase() == 'inactive'
                                        ? const Color(0xFFEF4444)
                                        : user.status?.toLowerCase() == 'on leave'
                                            ? const Color(0xFFF59E0B)
                                            : const Color(0xFF10B981))
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color:
                                        (user.status?.toLowerCase() == 'inactive'
                                                ? const Color(0xFFEF4444)
                                                : user.status?.toLowerCase() ==
                                                        'on leave'
                                                    ? const Color(0xFFF59E0B)
                                                    : const Color(0xFF10B981))
                                            .withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.circle,
                                      size: 8,
                                      color:
                                          user.status?.toLowerCase() == 'inactive'
                                              ? const Color(0xFFEF4444)
                                              : user.status?.toLowerCase() ==
                                                      'on leave'
                                                  ? const Color(0xFFF59E0B)
                                                  : const Color(0xFF10B981)),
                                  const SizedBox(width: 6),
                                  Text(
                                    user.status?.isNotEmpty == true
                                        ? user.status!
                                        : 'Active',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color:
                                          user.status?.toLowerCase() == 'inactive'
                                              ? const Color(0xFFEF4444)
                                              : user.status?.toLowerCase() ==
                                                      'on leave'
                                                  ? const Color(0xFFF59E0B)
                                                  : const Color(0xFF10B981),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // 3 Circular Social Brand Buttons (Image 4 bottom left)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/linkedin.png',
                                urlStr: user.socialLinkedin,
                                platform: 'LinkedIn',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                              const SizedBox(width: 12),
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/github.png',
                                urlStr: user.socialGithub,
                                platform: 'GitHub',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                              const SizedBox(width: 12),
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/instagram.png',
                                urlStr: user.socialInstagram,
                                platform: 'Instagram',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

                // ==========================================
                // RIGHT SIDE (58% Width): Image 4 Layout
                // ==========================================
                Expanded(
                  flex: 58,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
                    child: LayoutBuilder(
                      builder: (context, rightConstraints) {
                        return Scrollbar(
                          thumbVisibility: false,
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                  minHeight: rightConstraints.maxHeight),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Info Items (Matching Image 4)
                                  _buildDetailRow(
                                    LucideIcons.contact,
                                    'Employee ID',
                                    resolvedEmpId,
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.mail,
                            'Email',
                            user.email.isNotEmpty ? user.email : '—',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.phone,
                            'Phone',
                            user.phone?.isNotEmpty == true ? user.phone! : '—',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.calendar,
                            'Date of Birth',
                            _formatDate(user.dob),
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.calendarDays,
                            'Joining Date',
                            _formatDate(user.joiningDate),
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 20),

                          // About Section
                          Text(
                            'About',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            user.about?.isNotEmpty == true
                                ? user.about!
                                : 'No bio provided.',
                            style: TextStyle(
                              fontSize: 13,
                              color: textPrimary,
                              height: 1.4,
                            ),
                          ),
                          if (user.education?.isNotEmpty == true) ...[
                            const SizedBox(height: 18),
                            Divider(
                                color: borderCol.withValues(alpha: 0.5),
                                height: 1),
                            const SizedBox(height: 18),
                            Text(
                              'Education',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              user.education!,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),

                          // Skills Section (Mint Green Chips)
                          Text(
                            'Skills',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          displaySkills.isEmpty
                              ? Text(
                                  'No skills listed',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: textSecondary,
                                    fontStyle: FontStyle.italic,
                                  ),
                                )
                              : Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: displaySkills
                                      .map((sk) => Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF10B981)
                                                  .withValues(alpha: 0.1),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              border: Border.all(
                                                  color: const Color(0xFF10B981)
                                                      .withValues(alpha: 0.3)),
                                            ),
                                            child: Text(
                                              sk,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF059669),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    ),

            // Top Right Close 'X' Button
            Positioned(
              top: 16,
              right: 16,
              child: IconButton(
                icon: const Icon(LucideIcons.x, size: 20),
                color: textSecondary,
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Close',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCircularSocialBtn({
    required String assetPath,
    required String? urlStr,
    required String platform,
    required bool isDark,
    required Color borderCol,
  }) {
    final hasUrl = urlStr != null && urlStr.trim().isNotEmpty;
    return Tooltip(
      message: hasUrl
          ? '$platform Profile: ${urlStr.trim()}'
          : '$platform (Not provided)',
      child: Opacity(
        opacity: hasUrl ? 1.0 : 0.35,
        child: InkWell(
          onTap: hasUrl ? () => _launchUrl(urlStr.trim()) : null,
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: borderCol),
              boxShadow: hasUrl
                  ? [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      )
                    ]
                  : null,
            ),
            child: Image.asset(assetPath, width: 20, height: 20),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value,
      Color primaryCol, Color secondaryCol) {
    return Row(
      children: [
        Icon(icon, size: 16, color: _kAccent),
        const SizedBox(width: 10),
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: secondaryCol,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: primaryCol,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
