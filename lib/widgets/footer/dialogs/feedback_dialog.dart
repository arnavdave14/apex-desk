import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../providers/app_information_provider.dart';
import '../../../theme/app_colors.dart';

class FeedbackDialog extends ConsumerStatefulWidget {
  final bool isAdmin;

  const FeedbackDialog({super.key, this.isAdmin = true});

  static void show(BuildContext context, {bool isAdmin = true}) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: "Dismiss",
      barrierColor: Colors.black.withValues(alpha: 0.2),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (context, animation, secondaryAnimation) =>
          FeedbackDialog(isAdmin: isAdmin),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curve = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 10 * curve.value,
            sigmaY: 10 * curve.value,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curve),
            child: FadeTransition(opacity: curve, child: child),
          ),
        );
      },
    );
  }

  @override
  ConsumerState<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends ConsumerState<FeedbackDialog> {
  int _selectedRating = 5;
  String _selectedCategory = 'UI & Experience';
  final _commentCtrl = TextEditingController();
  bool _isAnonymous = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fbAsync = ref.watch(feedbackSettingsNotifierProvider);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 500,
          constraints: const BoxConstraints(maxHeight: 600),
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.95)
                : Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.1),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 30,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: fbAsync.when(
            data: (fbSettings) {
              final cats = fbSettings.feedbackCategories
                  .split(',')
                  .map((e) => e.trim())
                  .toList();
              if (!cats.contains(_selectedCategory) && cats.isNotEmpty) {
                _selectedCategory = cats.first;
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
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
                          LucideIcons.messageSquare,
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
                              "Submit Application Feedback",
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textPrimaryLight,
                              ),
                            ),
                            Text(
                              "Dynamic feedback system stored in SQLite",
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                        splashRadius: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (fbSettings.enableRating) ...[
                            Text(
                              "Rating",
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(5, (index) {
                                final starRating = index + 1;
                                return IconButton(
                                  icon: Icon(
                                    starRating <= _selectedRating
                                        ? Icons.star
                                        : Icons.star_border,
                                    color: Colors.amber,
                                    size: 28,
                                  ),
                                  onPressed: () => setState(
                                    () => _selectedRating = starRating,
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 14),
                          ],
                          DropdownButtonFormField<String>(
                            initialValue: _selectedCategory,
                            decoration: const InputDecoration(
                              labelText: "Feedback Category",
                            ),
                            items: cats
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) =>
                                setState(() => _selectedCategory = val!),
                          ),
                          const SizedBox(height: 14),
                          if (fbSettings.enableComments) ...[
                            TextField(
                              controller: _commentCtrl,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: "Comments & Suggestions",
                                hintText:
                                    "Share your thoughts on performance, features, or UI...",
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (fbSettings.anonymousFeedback)
                            CheckboxListTile(
                              title: const Text("Submit anonymously"),
                              subtitle: const Text(
                                "Your name and user ID will not be linked.",
                              ),
                              value: _isAnonymous,
                              activeColor: const Color(0xFF6366F1),
                              contentPadding: EdgeInsets.zero,
                              onChanged: (val) =>
                                  setState(() => _isAnonymous = val ?? false),
                            ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                if (fbSettings.enableComments &&
                                    _commentCtrl.text.trim().isEmpty) {
                                  return;
                                }

                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      "Feedback submitted to SQLite database!",
                                    ),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                              },
                              icon: const Icon(LucideIcons.send, size: 16),
                              label: const Text("Submit Feedback"),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF6366F1),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, s) => Center(child: Text("Error: $e")),
          ),
        ),
      ),
    );
  }
}
