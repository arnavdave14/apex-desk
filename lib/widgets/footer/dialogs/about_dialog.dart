import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../models/footer_config.dart';
import '../../../providers/app_information_provider.dart';
import '../../../utils/url_launcher_utils.dart';
import '../../../services/api_config.dart';

class AboutDialogWidget extends ConsumerWidget {
  final FooterConfig? config;

  const AboutDialogWidget({super.key, this.config});

  static void show(BuildContext context, [FooterConfig? config]) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Dismiss",
      barrierColor: Colors.black.withValues(alpha: 0.2),
      transitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (context, animation, secondaryAnimation) =>
          AboutDialogWidget(config: config),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curve = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 12 * curve.value,
            sigmaY: 12 * curve.value,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curve),
            child: FadeTransition(opacity: curve, child: child),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final companyAsync = ref.watch(companyProfileNotifierProvider);
    final aboutAsync = ref.watch(aboutInformationNotifierProvider);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 520,
          constraints: const BoxConstraints(maxHeight: 680),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 40,
                offset: const Offset(0, 15),
              ),
            ],
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.1),
            ),
          ),
          child: companyAsync.when(
            data: (company) => aboutAsync.when(
              data: (about) => SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(width: 32),
                        Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF6366F1,
                                ).withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child:
                                  company.logoUrl != null &&
                                      company.logoUrl!.isNotEmpty
                                   ? Image.network(
                                       company.logoUrl!.startsWith('http')
                                           ? company.logoUrl!
                                           : '${ApiConfig.baseUrl}${company.logoUrl!}',
                                       width: 36,
                                       height: 36,
                                      errorBuilder: (context, error, stackTrace) => const Icon(
                                        LucideIcons.building2,
                                        color: Color(0xFF6366F1),
                                        size: 36,
                                      ),
                                    )
                                  : const Icon(
                                      LucideIcons.building2,
                                      color: Color(0xFF6366F1),
                                      size: 36,
                                    ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              company.companyName,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              company.tagline,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF6366F1,
                                ).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                about.version,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF6366F1),
                                ),
                              ),
                            ),
                          ],
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                          splashRadius: 20,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Divider(color: isDark ? Colors.white12 : Colors.black12),
                    const SizedBox(height: 16),
                    Text(
                      about.appDescription,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildInfoCard("Mission", about.mission, isDark),
                    const SizedBox(height: 10),
                    _buildInfoCard("Vision", about.vision, isDark),
                    const SizedBox(height: 10),
                    _buildInfoCard("History", about.history, isDark),
                    const SizedBox(height: 16),
                    Divider(color: isDark ? Colors.white12 : Colors.black12),
                    const SizedBox(height: 12),
                    _buildContactItem(
                      Icons.email_outlined,
                      company.email,
                      isDark,
                    ),
                    _buildContactItem(
                      Icons.phone_outlined,
                      company.phone,
                      isDark,
                    ),
                    _buildContactItem(
                      Icons.location_on_outlined,
                      company.address,
                      isDark,
                    ),
                    if (company.website != null && company.website!.isNotEmpty)
                      InkWell(
                        onTap: () => UrlLauncherUtils.openExternalUrl(
                          context,
                          company.website!,
                        ),
                        child: _buildContactItem(
                          Icons.language,
                          company.website!,
                          isDark,
                          isLink: true,
                        ),
                      ),
                    const SizedBox(height: 16),
                    Text(
                      about.copyright,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ),
                  ],
                ),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, s) => Text("Error: $e"),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, s) => Text("Error: $e"),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(String title, String content, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xFF6366F1),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            content,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactItem(
    IconData icon,
    String text,
    bool isDark, {
    bool isLink = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: isDark ? Colors.white54 : Colors.black54),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: isLink
                    ? const Color(0xFF6366F1)
                    : (isDark ? Colors.white70 : Colors.black87),
                decoration: isLink
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
