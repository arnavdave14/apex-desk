import 'package:flutter/material.dart';
import 'quick_search_bar.dart';

/// Desktop-style page header — aligned with Employee Management design language.
/// Replaces the old glassmorphic hero banner.
class HeroSection extends StatelessWidget {
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final List<Map<String, dynamic>> searchItems;

  const HeroSection({
    super.key,
    required this.searchController,
    required this.searchFocusNode,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.searchItems,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Page Header (title + subtitle) ──────────────────
        Center(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Office Management System',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                  letterSpacing: -0.5,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Streamline your workflow, manage leads, and track attendance seamlessly.\nEverything your company needs in one centralized platform.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 32),

        // ── Global Search Bar ────────────────────────────────────────────────
        Center(
          child: QuickSearchBar(
            searchController: searchController,
            searchFocusNode: searchFocusNode,
            searchQuery: searchQuery,
            onChanged: onSearchChanged,
            onClear: onSearchClear,
            searchItems: searchItems,
            dropdownOutsideBanner: true,
          ),
        ),
      ],
    );
  }
}
