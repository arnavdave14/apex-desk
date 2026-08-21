import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/footer_config.dart';
import '../../providers/footer_provider.dart';
import '../desktop_skeleton_loader.dart';
import 'panel_header.dart';
import 'information_menu_row.dart';
import 'footer_bottom_bar.dart';

import 'dialogs/about_dialog.dart';
import 'dialogs/help_center_dialog.dart';
import 'dialogs/faq_dialog.dart';
import 'dialogs/keyboard_shortcuts_dialog.dart';
import 'dialogs/support_dialog.dart';
import 'dialogs/feedback_dialog.dart';

class ApplicationInformationPanel extends ConsumerStatefulWidget {
  final bool isAdmin;

  const ApplicationInformationPanel({super.key, this.isAdmin = false});

  @override
  ConsumerState<ApplicationInformationPanel> createState() =>
      _ApplicationInformationPanelState();
}

class _ApplicationInformationPanelState
    extends ConsumerState<ApplicationInformationPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    final curve = CurvedAnimation(
      parent: _entryController,
      curve: Curves.easeOutCubic,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(curve);
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(curve);

    _entryController.forward();
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  void _handleAction(
    BuildContext context,
    String actionId,
    FooterConfig config,
  ) {
    switch (actionId) {
      case 'about':
        AboutDialogWidget.show(context, config);
        break;
      case 'help_center':
        HelpCenterDialog.show(context, isAdmin: widget.isAdmin);
        break;
      case 'faq':
        FaqDialog.show(
          context,
          roleFilter: widget.isAdmin ? 'Admin' : 'Employee',
        );
        break;
      case 'keyboard_shortcuts':
        KeyboardShortcutsDialog.show(
          context,
          roleFilter: widget.isAdmin ? 'Admin' : 'Employee',
        );
        break;
      case 'support':
        SupportDialog.show(context, isAdmin: widget.isAdmin);
        break;
      case 'feedback':
        FeedbackDialog.show(context, isAdmin: widget.isAdmin);
        break;
      default:
        AboutDialogWidget.show(context, config);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final configAsync = ref.watch(footerConfigProvider);

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: configAsync.when(
            data: (config) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PanelHeader(config: config, isDark: isDark),
                  const SizedBox(height: 24),
                  InformationMenuRow(
                    config: config,
                    isDark: isDark,
                    onAction: (id) => _handleAction(context, id, config),
                  ),
                  const SizedBox(height: 24),
                  FooterBottomBar(
                    version: config.version,
                    companyName: config.companyName,
                    isServerOnline: config.isServerOnline,
                    isDark: isDark,
                  ),
                ],
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: DesktopSkeletonLoader(
                width: double.infinity,
                height: 120,
                borderRadius: 12,
              ),
            ),
            error: (err, stack) => const Text(
              "Error loading configuration.",
              style: TextStyle(color: Colors.red),
            ),
          ),
        ),
      ),
    );
  }
}
