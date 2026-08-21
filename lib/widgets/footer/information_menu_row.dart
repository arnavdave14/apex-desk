import 'package:flutter/material.dart';
import '../../models/footer_config.dart';
import 'animated_text_button.dart';

class InformationMenuRow extends StatelessWidget {
  final FooterConfig config;
  final bool isDark;
  final Function(String actionId) onAction;

  const InformationMenuRow({
    super.key,
    required this.config,
    required this.isDark,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final visibleItems = config.informationItems
        .where((item) => item.isVisible)
        .toList();

    if (visibleItems.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceEvenly,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 16,
        spacing: 16,
        children: visibleItems.map((item) {
          return AnimatedTextButton(
            text: item.title,
            onTap: () => onAction(item.actionId),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
            hoverColor: isDark ? Colors.white : const Color(0xFF6366F1),
          );
        }).toList(),
      ),
    );
  }
}
