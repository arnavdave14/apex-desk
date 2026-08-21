import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../providers/app_information_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../utils/url_launcher_utils.dart';
import '../../desktop_skeleton_loader.dart';

class HelpCenterDialog extends ConsumerWidget {
  final bool isAdmin;

  const HelpCenterDialog({super.key, this.isAdmin = true});

  static void show(BuildContext context, {bool isAdmin = true}) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Dismiss Help Center",
      barrierColor: Colors.black.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) => Align(
        alignment: Alignment.centerRight,
        child: HelpCenterDialog(isAdmin: isAdmin),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curve = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 8 * curve.value,
            sigmaY: 8 * curve.value,
          ),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1.0, 0.0),
              end: Offset.zero,
            ).animate(curve),
            child: FadeTransition(opacity: curve, child: child),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final helpAsync = ref.watch(helpCenterNotifierProvider);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: 520,
        height: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1E293B).withValues(alpha: 0.98)
              : Colors.white.withValues(alpha: 0.98),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 40,
              offset: const Offset(-10, 0),
            ),
          ],
          border: Border(
            left: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.1),
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.bookOpen,
                    color: Color(0xFF6366F1),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAdmin
                            ? "Admin Help Center Drawer"
                            : "Employee Operations Guide",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : AppColors.textPrimaryLight,
                        ),
                      ),
                      Text(
                        "Right-side Fluent Desktop Drawer",
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                    splashRadius: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Expanded(
              child: helpAsync.when(
                data: (help) {
                  final guideText = isAdmin
                      ? help.adminGuide
                      : help.employeeGuide;

                  return SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.indigo.shade50,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    isAdmin
                                        ? LucideIcons.shieldCheck
                                        : LucideIcons.userCheck,
                                    size: 18,
                                    color: const Color(0xFF6366F1),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isAdmin
                                        ? "Administrator Operations Manual"
                                        : "Employee Operations Manual",
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF6366F1),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                guideText,
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.6,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (help.documentationLinks != null &&
                            help.documentationLinks!.isNotEmpty) ...[
                          _buildResourceLink(
                            context,
                            LucideIcons.fileText,
                            "Online Documentation",
                            help.documentationLinks!,
                            isDark,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (help.tutorialLinks != null &&
                            help.tutorialLinks!.isNotEmpty) ...[
                          _buildResourceLink(
                            context,
                            LucideIcons.video,
                            "Video Tutorials",
                            help.tutorialLinks!,
                            isDark,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (help.documentationPdfPath != null &&
                            help.documentationPdfPath!.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark ? Colors.white12 : Colors.black12,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  LucideIcons.fileCode,
                                  color: Colors.amber,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    "PDF Manual Path: ${help.documentationPdfPath}",
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
                loading: () =>
                    const DesktopSkeletonList(itemCount: 5, itemHeight: 70),
                error: (e, s) =>
                    Center(child: Text("Error loading help documentation: $e")),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResourceLink(
    BuildContext context,
    IconData icon,
    String title,
    String url,
    bool isDark,
  ) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: InkWell(
        onTap: () => UrlLauncherUtils.openExternalUrl(context, url),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
          ),
          child: Row(
            children: [
              Icon(icon, color: const Color(0xFF6366F1), size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              const Icon(
                LucideIcons.externalLink,
                size: 16,
                color: Color(0xFF6366F1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
