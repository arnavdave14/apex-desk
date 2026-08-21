import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/user_model.dart';

class EmployeeProfileModal extends StatelessWidget {
  final UserModel user;

  const EmployeeProfileModal({
    super.key,
    required this.user,
  });

  static const Color _kAccent = Color(0xFF6366F1);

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
    final leftBg = isDark ? const Color(0xFF0F172A).withValues(alpha: 0.5) : const Color(0xFFF8FAFC);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final avatarBg = _getAvatarColor(user.name);
    final displaySkills = user.skills.isEmpty
        ? ['Flutter', 'Python', 'PostgreSQL', 'AWS']
        : user.skills;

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
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                    decoration: BoxDecoration(
                      color: leftBg,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        bottomLeft: Radius.circular(20),
                      ),
                      border: Border(right: BorderSide(color: borderCol)),
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Large Avatar with Green Active Dot
                          Stack(
                            children: [
                              CircleAvatar(
                                radius: 52,
                                backgroundColor: avatarBg,
                                backgroundImage: (user.profileImageUrl != null &&
                                        user.profileImageUrl!.isNotEmpty)
                                    ? NetworkImage(user.profileImageUrl!)
                                    : null,
                                child: (user.profileImageUrl == null || user.profileImageUrl!.isEmpty)
                                    ? Text(
                                        user.initial,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 38,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      )
                                    : null,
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
                                    border: Border.all(color: bgCard, width: 2.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),

                          // Full Name
                          Text(
                            user.name.isNotEmpty ? user.name : 'Rahul Sharma',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Designation
                          Text(
                            user.designation?.isNotEmpty == true
                                ? user.designation!
                                : 'Software Developer',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _kAccent,
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Department
                          Text(
                            user.department?.isNotEmpty == true ? user.department! : 'Engineering',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Active Badge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.circle, size: 8, color: Color(0xFF10B981)),
                                SizedBox(width: 6),
                                Text(
                                  'Active',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // 3 Circular Social Brand Buttons (Image 4 bottom left)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/linkedin.png',
                                urlStr: user.socialLinkedin ?? 'https://linkedin.com',
                                tooltip: 'LinkedIn Profile',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                              const SizedBox(width: 12),
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/github.png',
                                urlStr: user.socialGithub ?? 'https://github.com',
                                tooltip: 'GitHub Profile',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                              const SizedBox(width: 12),
                              _buildCircularSocialBtn(
                                assetPath: 'assets/images/instagram.png',
                                urlStr: user.socialInstagram ?? 'https://instagram.com',
                                tooltip: 'Instagram Profile',
                                isDark: isDark,
                                borderCol: borderCol,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ==========================================
                // RIGHT SIDE (58% Width): Image 4 Layout
                // ==========================================
                Expanded(
                  flex: 58,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 36, 28, 24),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Info Items (Matching Image 4)
                          _buildDetailRow(
                            LucideIcons.contact,
                            'Employee ID',
                            user.employeeId ?? 'EMP-002',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.mail,
                            'Email',
                            user.email.isNotEmpty ? user.email : 'rahul@officepro.com',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.phone,
                            'Phone',
                            user.phone?.isNotEmpty == true
                                ? user.phone!
                                : '+91 98765 43210',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.calendar,
                            'Date of Birth',
                            user.dob?.isNotEmpty == true
                                ? user.dob!
                                : '12 Aug 1996',
                            textPrimary,
                            textSecondary,
                          ),
                          const SizedBox(height: 12),
                          _buildDetailRow(
                            LucideIcons.calendarDays,
                            'Joining Date',
                            user.joiningDate?.isNotEmpty == true
                                ? user.joiningDate!
                                : '12 Aug 2024',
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
                                : 'Passionate about building scalable products.',
                            style: TextStyle(
                              fontSize: 13,
                              color: textPrimary,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Divider(
                              color: borderCol.withValues(alpha: 0.5),
                              height: 1),
                          const SizedBox(height: 18),

                          // Education Section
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
                            user.education?.isNotEmpty == true
                                ? user.education!
                                : 'B.Tech - Computer Science',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Skills Section (Mint Green Chips - Image 4)
                          Text(
                            'Skills',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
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
                ),
              ],
            ),

            // Top Right Close 'X' Button (Matching Image 4)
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
    required String urlStr,
    required String tooltip,
    required bool isDark,
    required Color borderCol,
  }) {
    return InkWell(
      onTap: () => _launchUrl(urlStr),
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: borderCol),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
              blurRadius: 8,
              offset: const Offset(0, 3),
            )
          ],
        ),
        child: Image.asset(assetPath, width: 20, height: 20),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value, Color primaryCol, Color secondaryCol) {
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
