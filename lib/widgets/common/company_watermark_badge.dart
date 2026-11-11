import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/settings_provider.dart';
import '../universal_image.dart';

/// Displays dynamic company branding (name, optional logo, and tagline)
/// sourced from [companySettingsProvider] for corner watermarks.
class CompanyWatermarkBadge extends ConsumerWidget {
  final double titleFontSize;
  final double taglineFontSize;
  final double ruleWidth;

  const CompanyWatermarkBadge({
    super.key,
    this.titleFontSize = 20,
    this.taglineFontSize = 8.5,
    this.ruleWidth = 120,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(companySettingsProvider);
    final companyTitle = settings.displayCompanyName.toUpperCase();
    final tagline = settings.displayTagline.toUpperCase();
    final logoUrl = settings.companyLogoUrl.trim();

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (logoUrl.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: UniversalImage(
              logoUrl,
              width: 34,
              height: 34,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              companyTitle,
              style: GoogleFonts.inter(
                fontSize: titleFontSize,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF0F4C81),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: ruleWidth,
              height: 2.5,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB),
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tagline,
              style: GoogleFonts.inter(
                fontSize: taglineFontSize,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF64748B),
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

