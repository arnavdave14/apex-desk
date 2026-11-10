import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/document_model.dart';
import '../../providers/document_provider.dart';
import '../../theme/app_colors.dart';
import '../../services/document_service.dart';
import 'package:path/path.dart' as p;
import '../../utils/hindi_transliteration.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/document_storage_service.dart';
import '../../widgets/dialogs/whatsapp_reminder_dialog.dart';
import '../../widgets/common/apex_action_menu.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../utils/legacy_hindi_decoder.dart';
import 'ledger_slidebar.dart';
import '../../providers/document_auth_provider.dart';
import '../auth/document_section_login_screen.dart';
import '../../widgets/dialogs/change_password_dialog.dart';
import '../../providers/license_provider.dart';
import '../auth/document_section_activation_screen.dart';
import '../../widgets/dialogs/license_info_dialog.dart';
import '../../widgets/dialogs/data_transfer_dialog.dart';
import '../../widgets/dialogs/document_followup_dialog.dart';
import '../../services/auth_service.dart';
import '../../providers/auth_provider.dart';

// ─── Top-Level Screen ──────────────────────────────────────────────────────
class AdminDocumentsScreen extends ConsumerStatefulWidget {
  final int initialTabIndex;
  const AdminDocumentsScreen({super.key, this.initialTabIndex = 0});

  @override
  ConsumerState<AdminDocumentsScreen> createState() => _AdminDocumentsScreenState();
}

class _AdminDocumentsScreenState extends ConsumerState<AdminDocumentsScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  bool _isSettingsUnlocked = false;
  bool _isPasswordDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _initTabController(initialIndex: widget.initialTabIndex);
  }

  void _initTabController({int initialIndex = 0}) {
    final maxLen = _isSettingsUnlocked ? 3 : 2;
    _tabController = TabController(
      length: maxLen,
      vsync: this,
      initialIndex: initialIndex.clamp(0, maxLen - 1),
    );
    _tabController.addListener(_handleTabChange);
  }

  void _handleTabChange() {
    if (!_tabController.indexIsChanging) {
      if (_tabController.index == 1) {
        ref.read(documentListProvider.notifier).loadDocuments();
      } else if (_tabController.index == 2 && _isSettingsUnlocked) {
        ref.read(documentTypesProvider.notifier).loadTypes();
      }
      setState(() {});
    }
  }

  Future<void> _toggleSettingsAccess() async {
    if (_isSettingsUnlocked) {
      // Locking and Hiding
      // Agar user tab 2 (Document Settings) par hai, pehle smoothly All Reports (tab 1) par switch karein
      if (_tabController.index == 2) {
        _tabController.animateTo(1);
        await Future.delayed(const Duration(milliseconds: 320));
      }
      final targetIndex = _tabController.index == 2 ? 1 : _tabController.index;
      _tabController.removeListener(_handleTabChange);
      _tabController.dispose();
      setState(() {
        _isSettingsUnlocked = false;
        _initTabController(initialIndex: targetIndex);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document Settings locked and hidden.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Color(0xFF334155),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } else {
      // Unlocking and Showing
      final curIndex = _tabController.index;
      _tabController.removeListener(_handleTabChange);
      _tabController.dispose();
      setState(() {
        _isSettingsUnlocked = true;
        _initTabController(initialIndex: curIndex);
      });
      // Smoothly switch to Document Settings tab (Tab 2)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _tabController.animateTo(2);
        }
      });
      ref.read(documentTypesProvider.notifier).loadTypes();
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Document Settings unlocked.'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.success,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _showPasswordDialog() async {
    if (_isPasswordDialogOpen) return;
    _isPasswordDialogOpen = true;

    try {
      final success = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => _PasswordUnlockDialog(isSettingsUnlocked: _isSettingsUnlocked),
      );
      if (success == true && mounted) {
        await _toggleSettingsAccess();
      }
    } finally {
      _isPasswordDialogOpen = false;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _showChangePasswordDialog() async {
    await ChangePasswordDialog.show(context);
  }

  Future<void> _showLicenseInfoDialog() async {
    final licenseState = ref.read(licenseProvider);
    if (licenseState.isActivated) {
      await LicenseInfoDialog.show(context);
    } else {
      ref.read(licenseProvider.notifier).checkLicense();
    }
  }

  Future<void> _showLogoutConfirmationDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final dIsDark = Theme.of(ctx).brightness == Brightness.dark;
        final bg = dIsDark ? const Color(0xFF1E293B) : Colors.white;
        final textColor = dIsDark ? Colors.white : const Color(0xFF0F172A);
        final subTextColor = dIsDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

        return AlertDialog(
          backgroundColor: bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          surfaceTintColor: Colors.transparent,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (dIsDark ? Colors.red.shade900 : Colors.red.shade50).withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(LucideIcons.logOut, size: 18, color: Colors.red.shade600),
              ),
              const SizedBox(width: 12),
              Text(
                'Confirm Logout',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to logout?',
            style: TextStyle(
              fontSize: 13,
              color: subTextColor,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(fontSize: 12)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: const Text(
                'Confirm Logout',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      // 1. Invalidate session via AuthService
      await AuthService().logout();
      // 2. Clear document section auth state (triggers rebuild to DocumentSectionLoginScreen)
      ref.read(documentAuthProvider.notifier).logout();
      // 3. Clear currentUserProvider if active
      ref.read(currentUserProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final licenseState = ref.watch(licenseProvider);

    if (licenseState.isChecking) {
      return const Scaffold(
        backgroundColor: Color(0xFFEBF3FA),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1D6FDC)),
        ),
      );
    }

    if (!licenseState.isActivated) {
      return const DocumentSectionActivationScreen();
    }

    final authState = ref.watch(documentAuthProvider);
    if (authState.isChecking) {
      return const Scaffold(
        backgroundColor: Color(0xFFEBF3FA),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1D6FDC)),
        ),
      );
    }
    if (!authState.isAuthenticated) {
      return const DocumentSectionLoginScreen();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): _showPasswordDialog,
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): _showChangePasswordDialog,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): _showLicenseInfoDialog,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            child: Column(children: [
              _buildHeader(isDark),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _UploadDocumentTab(onUploaded: () => _tabController.animateTo(1)),
                    _AllReportsTab(onGoToUploadTab: () => _tabController.animateTo(0)),
                    if (_isSettingsUnlocked) const _DocumentSettingsTab(),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    final surf = isDark ? AppColors.surfaceDark : Colors.white;
    final border = isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0);

    return Container(
      decoration: BoxDecoration(
        color: surf,
        border: Border(bottom: BorderSide(color: border)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Title row with secret double-tap trigger as backup for Ctrl+H & Storage Folder button
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onDoubleTap: _showPasswordDialog,
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.25), blurRadius: 8, offset: const Offset(0, 3))],
                  ),
                  child: const Icon(LucideIcons.fileStack, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Documents',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                  Text('OCR-powered extraction · Dynamic schema · Smart search',
                    style: TextStyle(fontSize: 11,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                ]),
              ]),
            ),
            Row(
              children: [
                _HeaderBtn(
                  icon: LucideIcons.logOut,
                  label: 'Logout',
                  isDark: isDark,
                  tooltip: 'Logout from Document Section',
                  onTap: _showLogoutConfirmationDialog,
                ),
                const SizedBox(width: 8),
                _HeaderBtn(
                  icon: LucideIcons.package,
                  label: 'Data Transfer',
                  isDark: isDark,
                  tooltip: 'Export / Import Document Data (.apexdata)',
                  onTap: () {
                    DataTransferDialog.show(
                      context,
                      onImportCompleted: () {
                        ref.read(documentListProvider.notifier).loadDocuments();
                      },
                    );
                  },
                ),
                const SizedBox(width: 8),
                _HeaderBtn(
                  icon: LucideIcons.bookOpen,
                  label: 'Ledger',
                  isDark: isDark,
                  tooltip: 'Manage Parties & Ledger',
                  onTap: () {
                    showGeneralDialog(
                      context: context,
                      barrierDismissible: true,
                      barrierLabel: 'Ledger',
                      transitionDuration: const Duration(milliseconds: 300),
                      pageBuilder: (context, animation, secondaryAnimation) =>
                          LedgerSlidebar(onClose: () => Navigator.pop(context)),
                    );
                  },
                ),
                const SizedBox(width: 8),
                _HeaderBtn(
                  icon: LucideIcons.folderOpen,
                  label: 'Storage',
                  isDark: isDark,
                  tooltip: 'Open Documents Storage Folder',
                  onTap: () => DocumentStorageService.instance.openFolderInExplorer(DocumentFolderType.base),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Modern Animated Tab Bar with Left-to-Right Underline on Hover
        _DocHeaderTabBar(
          controller: _tabController,
          isDark: isDark,
          isSettingsUnlocked: _isSettingsUnlocked,
        ),
      ]),
    );
  }
}

// ─── Reusable compact header button ──────────────────────────────────────────
class _HeaderBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;

  const _HeaderBtn({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13,
                color: isDark ? Colors.white54 : const Color(0xFF64748B)),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white60 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PasswordUnlockDialog extends StatefulWidget {

  final bool isSettingsUnlocked;

  const _PasswordUnlockDialog({required this.isSettingsUnlocked});

  @override
  State<_PasswordUnlockDialog> createState() => _PasswordUnlockDialogState();
}

class _PasswordUnlockDialogState extends State<_PasswordUnlockDialog> {
  late final TextEditingController _pwdCtrl;
  bool _obscure = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _pwdCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _pwdCtrl.dispose();
    super.dispose();
  }

  void _verifyAndSubmit() {
    final entered = _pwdCtrl.text.trim();
    if (entered == 'internship') {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _errorText = 'Incorrect password. Access denied.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;

    return Dialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        width: 360,
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    widget.isSettingsUnlocked ? LucideIcons.lock : LucideIcons.unlock,
                    color: AppColors.primary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isSettingsUnlocked ? 'Lock Settings' : 'Admin Access Required',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.isSettingsUnlocked
                            ? 'Confirm password to hide settings'
                            : 'Enter password to unlock Document Settings',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _pwdCtrl,
              autofocus: true,
              obscureText: _obscure,
              onSubmitted: (_) => _verifyAndSubmit(),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white : Colors.black87,
              ),
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'Enter password...',
                errorText: _errorText,
                isDense: true,
                prefixIcon: const Icon(LucideIcons.keyRound, size: 15, color: AppColors.primary),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 16,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                filled: true,
                fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _verifyAndSubmit,
                  style: FilledButton.styleFrom(
                    backgroundColor: widget.isSettingsUnlocked ? const Color(0xFF475569) : AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: Text(
                    widget.isSettingsUnlocked ? 'Lock & Hide' : 'Unlock Settings',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DocHeaderTabBar extends StatelessWidget {
  final TabController controller;
  final bool isDark;
  final bool isSettingsUnlocked;

  const _DocHeaderTabBar({
    required this.controller,
    required this.isDark,
    required this.isSettingsUnlocked,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _DocAnimatedTabItem(
              title: 'Upload Document',
              isSelected: controller.index == 0,
              isDark: isDark,
              onTap: () => controller.animateTo(0),
            ),
            _DocAnimatedTabItem(
              title: 'All Reports',
              isSelected: controller.index == 1,
              isDark: isDark,
              onTap: () => controller.animateTo(1),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
              child: isSettingsUnlocked
                  ? AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: isSettingsUnlocked ? 1.0 : 0.0,
                      curve: Curves.easeInOut,
                      child: _DocAnimatedTabItem(
                        title: 'Document Settings',
                        isSelected: controller.index == 2,
                        isDark: isDark,
                        onTap: () => controller.animateTo(2),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}

class _DocAnimatedTabItem extends StatefulWidget {
  final String title;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  const _DocAnimatedTabItem({
    required this.title,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_DocAnimatedTabItem> createState() => _DocAnimatedTabItemState();
}

class _DocAnimatedTabItemState extends State<_DocAnimatedTabItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final textColor = widget.isSelected
        ? AppColors.primary
        : (_isHovered
            ? (widget.isDark ? Colors.white : AppColors.primary)
            : (widget.isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight));

    final showUnderline = widget.isSelected || _isHovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = true); }); },
      onExit: (_) { WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(() => _isHovered = false); }); },
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(right: 32),
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOut,
            tween: Tween<double>(begin: 0.0, end: showUnderline ? 1.0 : 0.0),
            builder: (context, progress, child) {
              return CustomPaint(
                painter: _TabUnderlinePainter(
                  progress: progress,
                  color: widget.isSelected
                      ? AppColors.primary
                      : AppColors.primary.withValues(alpha: 0.6),
                ),
                child: child,
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                widget.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: widget.isSelected ? FontWeight.w700 : (_isHovered ? FontWeight.w600 : FontWeight.w500),
                  color: textColor,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabUnderlinePainter extends CustomPainter {
  final double progress;
  final Color color;

  const _TabUnderlinePainter({
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.0) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final underlineWidth = size.width * progress.clamp(0.0, 1.0);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, size.height - 2.5, underlineWidth, 2.5),
      const Radius.circular(2),
    );
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _TabUnderlinePainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

// ═══════════════════════════════════════════════════════════════
// TAB 1 — UPLOAD DOCUMENT & BATCH QUEUE
// ═══════════════════════════════════════════════════════════════

class _UploadDocumentTab extends ConsumerStatefulWidget {
  final VoidCallback onUploaded;
  const _UploadDocumentTab({required this.onUploaded});

  @override
  ConsumerState<_UploadDocumentTab> createState() => _UploadDocumentTabState();
}

class _UploadDocumentTabState extends ConsumerState<_UploadDocumentTab>
    with AutomaticKeepAliveClientMixin {
  PlatformFile? _file;
  Uint8List? _bytes;
  final _titleCtrl = TextEditingController();
  int? _selectedTypeId;

  UploadStep _step = UploadStep.idle;
  String? _errorMsg;
  ProjectDocumentModel? _result;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final r = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'tiff', 'bmp', 'webp'],
      );
      if (r.isEmpty) return;

      if (r.length == 1) {
        // Single file mode
        final f = r.first;
        Uint8List? b = await f.readAsBytes();
        if (b.length > 25 * 1024 * 1024) {
          _show('File exceeds 25 MB limit', isError: true);
          return;
        }
        setState(() {
          _file = f;
          _bytes = b;
          _step = UploadStep.idle;
          _errorMsg = null;
          _result = null;
          if (_titleCtrl.text.trim().isEmpty) {
            _titleCtrl.text = f.name.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll(RegExp(r'[_-]'), ' ');
          }
        });
      } else {
        // Multi-file batch mode
        final List<BatchUploadItem> queue = [];
        for (final f in r) {
          Uint8List? b = await f.readAsBytes();
          if (b.length > 25 * 1024 * 1024) continue;
          final cleanTitle = f.name.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll(RegExp(r'[_-]'), ' ');
          queue.add(BatchUploadItem(
            id: '${DateTime.now().millisecondsSinceEpoch}_${queue.length}',
            filename: f.name,
            bytes: b,
            title: cleanTitle,
            typeId: _selectedTypeId,
          ));
        }

        if (queue.isEmpty) {
          _show('No valid files selected or files exceeded 25 MB', isError: true);
          return;
        }

        ref.read(batchUploadQueueProvider.notifier).setQueue(queue);
        setState(() {
          _file = null;
          _bytes = null;
          _step = UploadStep.idle;
        });
      }
    } catch (e) {
      _show('Error selecting file: $e', isError: true);
    }
  }

  void _processBatchQueue() {
    ref.read(batchUploadQueueProvider.notifier).processQueue();
  }

  void _retryBatchItem(String id) {
    ref.read(batchUploadQueueProvider.notifier).retryItem(id);
  }

  Future<void> _save() async {
    if (_bytes == null) { _show('Please select a file first', isError: true); return; }
    if (_titleCtrl.text.trim().isEmpty) { _show('Please enter a document title', isError: true); return; }
    if (_selectedTypeId == null) { _show('Please select a document type', isError: true); return; }

    setState(() { _step = UploadStep.uploading; _errorMsg = null; });

    try {
      await Future.delayed(const Duration(milliseconds: 300));
      setState(() => _step = UploadStep.ocr);
      await Future.delayed(const Duration(milliseconds: 300));
      setState(() => _step = UploadStep.extracting);

      final doc = await ref.read(documentListProvider.notifier).uploadAndProcess(
        fileBytes: _bytes!,
        filename: _file!.name,
        documentTypeId: _selectedTypeId,
        title: _titleCtrl.text.trim(),
      );

      setState(() => _step = UploadStep.saving);
      await Future.delayed(const Duration(milliseconds: 200));

      if (doc != null) {
        setState(() { _step = UploadStep.completed; _result = doc; });
        _show('Document processed successfully!');
      } else {
        setState(() { _step = UploadStep.failed; _errorMsg = 'Backend returned no result. Check server logs.'; });
      }
    } catch (e) {
      setState(() { _step = UploadStep.failed; _errorMsg = e.toString(); });
    }
  }

  void _reset() {
    setState(() {
      _file = null; _bytes = null; _step = UploadStep.idle;
      _errorMsg = null; _result = null; _selectedTypeId = null;
      _titleCtrl.clear();
    });
  }

  void _show(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? AppColors.error : AppColors.success,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 3),
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final queueState = ref.watch(batchUploadQueueProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Success result
            if (_result != null) ...[
              _SuccessCard(doc: _result!, onViewReports: widget.onUploaded, onUploadAnother: _reset, isDark: isDark),
              const SizedBox(height: 24),
            ],

            if (_step.isActive) ...[
              _StepProgressCard(step: _step, isDark: isDark),
              const SizedBox(height: 20),
            ],

            if (_step == UploadStep.failed) ...[
              _ErrorCard(message: _errorMsg ?? 'Processing failed', onRetry: _save, isDark: isDark),
              const SizedBox(height: 20),
            ],

            if (queueState.items.isNotEmpty) ...[
              // ── Multi-Document Batch Queue Card ──
              Container(
                decoration: _cardDecor(isDark),
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(children: [
                        const Icon(LucideIcons.files, color: AppColors.primary, size: 18),
                        const SizedBox(width: 8),
                        Text('Batch Upload Queue (${queueState.items.length} files)',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                        if (queueState.isProcessing) ...[
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.5, color: AppColors.primary)),
                              const SizedBox(width: 6),
                              Text(
                                'Processing ${queueState.completedCount + (queueState.isProcessing ? 1 : 0)} of ${queueState.totalCount}',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary),
                              ),
                            ]),
                          ),
                        ],
                      ]),
                      Row(children: [
                        if (queueState.items.any((it) => it.step == UploadStep.completed || it.isCancelled))
                          TextButton.icon(
                            onPressed: () => ref.read(batchUploadQueueProvider.notifier).clearFinished(),
                            icon: const Icon(LucideIcons.check, size: 13),
                            label: const Text('Clear Done', style: TextStyle(fontSize: 12)),
                          ),
                        TextButton.icon(
                          onPressed: queueState.isProcessing ? null : () => ref.read(batchUploadQueueProvider.notifier).clearQueue(),
                          icon: const Icon(LucideIcons.x, size: 14),
                          label: const Text('Clear Queue', style: TextStyle(fontSize: 12)),
                        ),
                      ]),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Queue Items List
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: queueState.items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, idx) {
                      final item = queueState.items[idx];
                      Color statusColor = const Color(0xFF64748B);
                      String statusText = 'Pending';
                      if (item.isCancelled || item.step == UploadStep.cancelled) {
                        statusColor = const Color(0xFF64748B);
                        statusText = 'Cancelled';
                      } else if (item.step == UploadStep.uploading) {
                        statusColor = AppColors.info;
                        statusText = 'Uploading...';
                      } else if (item.step == UploadStep.ocr) {
                        statusColor = AppColors.info;
                        statusText = 'OCR Scanning...';
                      } else if (item.step == UploadStep.extracting) {
                        statusColor = AppColors.warning;
                        statusText = 'AI Extracting...';
                      } else if (item.step == UploadStep.completed) {
                        statusColor = AppColors.success;
                        statusText = 'Completed';
                      } else if (item.step == UploadStep.failed) {
                        statusColor = AppColors.error;
                        statusText = item.error ?? 'Failed';
                      }

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.isCancelled ? LucideIcons.ban : LucideIcons.fileText,
                              size: 20,
                              color: statusColor,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.filename, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(statusText, style: TextStyle(fontSize: 11, color: statusColor, fontWeight: FontWeight.w500)),
                                ],
                              ),
                            ),
                            // Explicit Cancel Button on this upload
                            if (!item.isCancelled && item.step != UploadStep.completed) ...[
                              IconButton(
                                icon: const Icon(LucideIcons.circleX, size: 16, color: AppColors.error),
                                tooltip: 'Cancel this upload',
                                onPressed: () => ref.read(batchUploadQueueProvider.notifier).cancelItem(item.id),
                              ),
                            ],
                            if (item.step == UploadStep.failed || item.isCancelled) ...[
                              IconButton(
                                icon: const Icon(LucideIcons.refreshCw, size: 14, color: AppColors.primary),
                                tooltip: 'Retry this file',
                                onPressed: queueState.isProcessing ? null : () => _retryBatchItem(item.id),
                              ),
                            ],
                            if (item.step.isActive) ...[
                              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            ],
                            if (item.step == UploadStep.completed) ...[
                              const Icon(LucideIcons.checkCircle2, size: 18, color: AppColors.success),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 18),

                  // Batch Process Action
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    FilledButton.icon(
                      onPressed: queueState.isProcessing ? null : _processBatchQueue,
                      icon: queueState.isProcessing
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Icon(LucideIcons.play, size: 15),
                      label: Text(queueState.isProcessing ? 'Processing Batch...' : 'Process All Documents'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 20),
            ],

            if ((_step == UploadStep.idle || _step == UploadStep.failed) && queueState.items.isEmpty) ...[
              // Upload workspace card
              Container(
                decoration: _cardDecor(isDark),
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(LucideIcons.uploadCloud, color: AppColors.primary, size: 18),
                    const SizedBox(width: 8),
                    Text('Upload Document',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                  ]),
                  const SizedBox(height: 18),

                  // Main layout: file zone + form
                  LayoutBuilder(builder: (ctx, cx) {
                    final wide = cx.maxWidth > 600;
                    return Flex(
                      direction: wide ? Axis.horizontal : Axis.vertical,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Left: file area
                        SizedBox(
                          width: wide ? 240 : double.infinity,
                          child: _file == null
                              ? _FileDropZone(onPick: _pick, isDark: isDark)
                              : _FilePreviewBox(file: _file!, bytes: _bytes, onRemove: () => setState(() { _file = null; _bytes = null; }), isDark: isDark),
                        ),
                        if (wide) const SizedBox(width: 20) else const SizedBox(height: 16),

                        // Right: form
                        Expanded(child: _UploadForm(
                          titleCtrl: _titleCtrl,
                          selectedTypeId: _selectedTypeId,
                          onTypeChanged: (v) => setState(() => _selectedTypeId = v),
                          isDark: isDark,
                        )),
                      ],
                    );
                  }),
                  const SizedBox(height: 20),

                  // Actions
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(
                      onPressed: _reset,
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _file != null ? _save : null,
                      icon: const Icon(LucideIcons.sparkles, size: 15),
                      label: const Text('Save Document'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ]),
                ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class _FileDropZone extends StatelessWidget {
  final VoidCallback onPick;
  final bool isDark;
  const _FileDropZone({required this.onPick, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 200,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.uploadCloud, color: AppColors.primary, size: 26),
          ),
          const SizedBox(height: 12),
          Text('Drop file here or', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
          const SizedBox(height: 4),
          const Text('Browse Files', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
          const SizedBox(height: 10),
          Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
            for (final ext in ['PDF', 'JPG', 'PNG', 'TIFF', 'WEBP'])
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                ),
                child: Text(ext, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.primary)),
              ),
          ]),
          const SizedBox(height: 6),
          Text('Max 25 MB', style: TextStyle(fontSize: 10, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
        ]),
      ),
    );
  }
}

class _FilePreviewBox extends StatelessWidget {
  final PlatformFile file;
  final Uint8List? bytes;
  final VoidCallback onRemove;
  final bool isDark;
  const _FilePreviewBox({required this.file, required this.bytes, required this.onRemove, required this.isDark});

  String get ext => file.name.split('.').last.toUpperCase();
  bool get isImg => ['JPG','JPEG','PNG','WEBP','BMP','TIFF'].contains(ext);
  String get fmtSize {
    final s = bytes?.length ?? 0;
    if (s < 1024) return '$s B';
    if (s < 1024 * 1024) return '${(s / 1024).toStringAsFixed(1)} KB';
    return '${(s / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        if (isImg && bytes != null)
          Positioned.fill(child: Image.memory(bytes!, fit: BoxFit.cover))
        else
          Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(ext == 'PDF' ? LucideIcons.fileText : LucideIcons.file,
              size: 40, color: ext == 'PDF' ? const Color(0xFFEF4444) : AppColors.primary),
            const SizedBox(height: 8),
            Text(ext, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
            Text(fmtSize, style: TextStyle(fontSize: 11,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          ])),
        Positioned(left: 0, right: 0, bottom: 0, child: Container(
          color: Colors.black.withValues(alpha: 0.55),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(children: [
            Expanded(child: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11))),
            GestureDetector(onTap: onRemove, child: const Icon(LucideIcons.x, size: 14, color: Colors.white70)),
          ]),
        )),
      ]),
    );
  }
}

class _UploadForm extends ConsumerWidget {
  final TextEditingController titleCtrl;
  final int? selectedTypeId;
  final ValueChanged<int?> onTypeChanged;
  final bool isDark;
  const _UploadForm({required this.titleCtrl, required this.selectedTypeId, required this.onTypeChanged, required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final typesAsync = ref.watch(documentTypesProvider);
    final fillColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _label('Document Title *', isDark),
      const SizedBox(height: 6),
      TextField(
        controller: titleCtrl,
        decoration: InputDecoration(
          hintText: 'e.g. Blood Report — Rajesh Kumar May 2025',
          filled: true, fillColor: fillColor,
          border: border, enabledBorder: border, focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.primary)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          hintStyle: TextStyle(fontSize: 12, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
        ),
        style: TextStyle(fontSize: 13, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
      ),
      const SizedBox(height: 16),
      _label('Document Type *', isDark),
      const SizedBox(height: 6),
      typesAsync.when(
        data: (types) {
          if (types.isEmpty) {
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
              ),
              child: const Row(children: [
                Icon(LucideIcons.alertTriangle, color: AppColors.warning, size: 14),
                SizedBox(width: 8),
                Expanded(child: Text('No document types configured. Go to Document Settings to create one.',
                  style: TextStyle(fontSize: 12, color: AppColors.warning))),
              ]),
            );
          }
          final selectedType = types.where((t) => t.id == selectedTypeId).firstOrNull;
          return Theme(
            data: Theme.of(context).copyWith(
              popupMenuTheme: PopupMenuThemeData(
                shape: apexPopupMenuShape(isDark),
                elevation: 10,
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                surfaceTintColor: Colors.transparent,
              ),
            ),
            child: PopupMenuButton<int>(
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              tooltip: 'Select Document Type',
              onSelected: onTypeChanged,
              itemBuilder: (ctx) => types.map((t) {
                final isSelected = selectedTypeId == t.id;
                return PopupMenuItem<int>(
                  value: t.id,
                  height: 44,
                  padding: EdgeInsets.zero,
                  child: ApexMenuHoverTile(
                    label: t.name,
                    subtitle: '${t.fieldsCount} configured fields',
                    icon: LucideIcons.fileText,
                    isDark: isDark,
                    isSelected: isSelected,
                    trailing: isSelected
                        ? const Icon(LucideIcons.check, size: 15, color: AppColors.primary)
                        : null,
                  ),
                );
              }).toList(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: fillColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selectedTypeId != null
                        ? AppColors.primary.withValues(alpha: 0.5)
                        : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFCBD5E1)),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.fileType2,
                      size: 16,
                      color: selectedTypeId != null
                          ? AppColors.primary
                          : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        selectedType != null
                            ? '${selectedType.name} (${selectedType.fieldsCount} fields)'
                            : 'Select document type',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: selectedType != null ? FontWeight.w600 : FontWeight.normal,
                          color: selectedType != null
                              ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)
                              : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                      ),
                    ),
                    const Icon(LucideIcons.chevronDown, size: 16, color: AppColors.primary),
                  ],
                ),
              ),
            ),
          );
        },
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text('Error: $e', style: const TextStyle(color: AppColors.error, fontSize: 12)),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
        ),
        child: const Row(children: [
          Icon(LucideIcons.info, color: AppColors.primary, size: 13),
          SizedBox(width: 8),
          Expanded(child: Text('Only click Save Document after selecting a file and type. The system will upload, run OCR, and extract configured fields automatically.',
            style: TextStyle(fontSize: 11, color: AppColors.primary, height: 1.4))),
        ]),
      ),
    ]);
  }

  Widget _label(String text, bool isDark) => Text(text,
    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
      color: isDark ? AppColors.textSecondaryDark : const Color(0xFF374151)));
}

class _StepProgressCard extends StatelessWidget {
  final UploadStep step;
  final bool isDark;
  const _StepProgressCard({required this.step, required this.isDark});

  static const _steps = [
    (UploadStep.uploading, 'Uploading', LucideIcons.uploadCloud),
    (UploadStep.ocr, 'OCR Processing', LucideIcons.scanText),
    (UploadStep.extracting, 'Auto Extraction', LucideIcons.sparkles),
    (UploadStep.saving, 'Saving', LucideIcons.database),
    (UploadStep.completed, 'Completed', LucideIcons.checkCircle),
  ];

  bool _isDone(UploadStep s) {
    final order = [UploadStep.uploading, UploadStep.ocr, UploadStep.extracting, UploadStep.saving, UploadStep.completed];
    return order.indexOf(step) > order.indexOf(s);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary)),
          SizedBox(width: 12),
          Text('Processing Document...', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.primary)),
        ]),
        const SizedBox(height: 16),
        Row(children: _steps.map((s) {
          final (sStep, label, icon) = s;
          final isCurrent = step == sStep;
          final done = _isDone(sStep);
          final color = done ? AppColors.success : (isCurrent ? AppColors.primary : (isDark ? Colors.white24 : Colors.black26));

          return Expanded(child: Row(children: [
            Column(children: [
              Container(
                width: 30, height: 30,
                decoration: BoxDecoration(
                  color: done ? AppColors.success.withValues(alpha: 0.1) : (isCurrent ? AppColors.primary.withValues(alpha: 0.1) : Colors.transparent),
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: isCurrent ? 2 : 1.5),
                ),
                child: Icon(done ? LucideIcons.check : icon, size: 13, color: color),
              ),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontSize: 10, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal, color: color)),
            ]),
            if (s != _steps.last) Expanded(child: Container(
              height: 1.5,
              margin: const EdgeInsets.only(bottom: 22),
              color: done ? AppColors.success.withValues(alpha: 0.5) : (isDark ? Colors.white12 : Colors.black12),
            )),
          ]));
        }).toList()),
      ]),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final bool isDark;
  const _ErrorCard({required this.message, required this.onRetry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(LucideIcons.alertCircle, color: AppColors.error, size: 18),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Processing Failed', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.error)),
          const SizedBox(height: 2),
          Text(message, style: TextStyle(fontSize: 11,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
        ])),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(LucideIcons.refreshCw, size: 13),
          label: const Text('Retry', style: TextStyle(fontSize: 12)),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          ),
        ),
      ]),
    );
  }
}

class _SuccessCard extends StatelessWidget {
  final ProjectDocumentModel doc;
  final VoidCallback onViewReports;
  final VoidCallback onUploadAnother;
  final bool isDark;
  const _SuccessCard({required this.doc, required this.onViewReports, required this.onUploadAnother, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final extracted = doc.extractedData;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
            child: const Icon(LucideIcons.check, color: Colors.white, size: 14),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Document Processed Successfully!',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppColors.success)),
            const SizedBox(height: 2),
            Text('${doc.docUniqueId} · ${doc.title}',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
            if (doc.createdAt != null)
              Text('Uploaded: ${DateFormat('dd MMM yyyy, hh:mm a').format(doc.createdAt!.toLocal())}',
                style: TextStyle(fontSize: 10, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          ])),
          TextButton(onPressed: onUploadAnother, child: const Text('Upload Another', style: TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: onViewReports,
            style: FilledButton.styleFrom(backgroundColor: AppColors.success, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
            child: const Text('View in Reports', style: TextStyle(fontSize: 12)),
          ),
        ]),
        if (extracted.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: extracted.entries.where((e) => !e.key.startsWith('_') && e.key != 'description' && e.key != 'notes').take(6).map((e) {
            final conf = doc.confidenceFor(e.key);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${e.key}: ', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.primary)),
                Text('${e.value}', style: TextStyle(fontSize: 11,
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                if (conf != null && conf > 0) ...[
                  const SizedBox(width: 6),
                  _ConfidenceBadge(conf),
                ],
              ]),
            );
          }).toList()),
        ],
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// SHARED DOWNLOAD HELPER
// ═══════════════════════════════════════════════════════════════

Future<void> _downloadAndSaveDoc(BuildContext context, ProjectDocumentModel doc) async {
  try {
    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Downloading "${doc.originalFilename}"...'),
        behavior: SnackBarBehavior.floating,
      ));
    }
    final bytes = await DocumentService().downloadDocumentBytes(doc.id);
    if (bytes == null || bytes.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Download failed. Document file not found on server.'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ));
      }
      return;
    }

    String? savePath;
    if (!kIsWeb) {
      final savedFile = await DocumentStorageService.instance.saveDownloadFile(doc.originalFilename, bytes);
      savePath = savedFile.path;
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(savePath != null ? 'Saved to Downloads: ${p.basename(savePath)}' : 'Downloaded successfully!'),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Open Folder',
          textColor: Colors.white,
          onPressed: () => DocumentStorageService.instance.openFolderInExplorer(DocumentFolderType.downloads),
        ),
      ));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Download error: $e'),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}

// ═══════════════════════════════════════════════════════════════
// TAB 2 — ALL REPORTS
// ═══════════════════════════════════════════════════════════════

class _AllReportsTab extends ConsumerStatefulWidget {
  final VoidCallback? onGoToUploadTab;
  const _AllReportsTab({this.onGoToUploadTab});

  @override
  ConsumerState<_AllReportsTab> createState() => _AllReportsTabState();
}

// ─── PDF Export Helper Column & Field Presets ──────────────────────────────
const List<({String label, String key, String type, String hint})> kDocumentFieldPresets = [
  (label: 'दिनांक', key: 'doc_date', type: 'date', hint: 'e.g. 03 Jun 2026'),
  (label: 'क्रमांक', key: 'kramank', type: 'alphanumeric', hint: 'e.g. 441517'),
  (label: 'आवेदन क्रमांक', key: 'application_no', type: 'alphanumeric', hint: 'e.g. LMA-27052026-d1982'),
  (label: 'नाम प्रस्तुतकर्ता', key: 'applicant_name', type: 'text', hint: 'प्रस्तुतकर्ता का नाम'),
  (label: 'पता', key: 'address', type: 'text', hint: 'पता विवरण'),
  (label: 'कम्पनी का नाम (मेक)', key: 'make', type: 'text', hint: 'e.g. JOSHI SCALES'),
  (label: 'अधिकतम (मैट्रिक टन में)', key: 'capacity_max', type: 'decimal', hint: 'e.g. 100.00'),
  (label: 'सत्यापन शुल्क', key: 'verification_fee', type: 'decimal', hint: 'e.g. 2000.00'),
  (label: 'अन्य शुल्क', key: 'other_fee', type: 'decimal', hint: 'e.g. 4000.00'),
  (label: 'कुल जमा रु.', key: 'total_amount', type: 'decimal', hint: 'e.g. 6000.00'),
  (label: 'भुगतानकर्ता का नाम', key: 'payer_name', type: 'text', hint: 'भुगतानकर्ता का नाम'),
  (label: 'अगले सत्यापन का दिनांक', key: 'next_verification_date', type: 'date', hint: 'e.g. 02 Jun 2027'),
  (label: 'मोहर संख्या', key: 'seal_number', type: 'alphanumeric', hint: 'e.g. RJ-54'),
  (label: 'अधिकारी का नाम', key: 'officer_name', type: 'text', hint: 'विधिक मापविज्ञान अधिकारी'),
];

class _PdfColumn {
  final String label;
  final String key;
  final String Function(ProjectDocumentModel doc, int index) getter;
  final pw.Alignment alignment;
  final double flex;

  _PdfColumn({
    required this.label,
    required this.key,
    required this.getter,
    this.alignment = pw.Alignment.centerLeft,
    this.flex = 1.0,
  });
}

/// Evaluates whether a document's extracted fields are completely filled.
/// If ANY schema field is missing, empty, or 'Not found' -> 'Needs Review'.
/// If ALL fields have valid data -> 'Completed'.
String _evaluateDocStatus(List<ExtractionFieldModel> fields, Map<String, dynamic> data) {
  if (fields.isNotEmpty) {
    for (final f in fields) {
      final v = data[f.fieldKey]?.toString().trim();
      if (v == null || v.isEmpty || v.toLowerCase() == 'not found' || v == '-') {
        return 'Needs Review';
      }
    }
    return 'Completed';
  }
  for (final e in data.entries) {
    if (e.key.startsWith('_') || e.key == 'raw_text') continue;
    final v = e.value?.toString().trim();
    if (v == null || v.isEmpty || v.toLowerCase() == 'not found' || v == '-') {
      return 'Needs Review';
    }
  }
  return data.isNotEmpty ? 'Completed' : 'Needs Review';
}

// ─── Compact Month + Year Calendar Dialog ──────────────────────────────────
class _MonthYearPickerDialog extends StatefulWidget {
  final int initialYear;
  final int? initialMonth;

  const _MonthYearPickerDialog({
    required this.initialYear,
    this.initialMonth,
  });

  @override
  State<_MonthYearPickerDialog> createState() => _MonthYearPickerDialogState();
}

class _MonthYearPickerDialogState extends State<_MonthYearPickerDialog> {
  late int _year;
  int? _selectedMonth;

  @override
  void initState() {
    super.initState();
    _year = widget.initialYear;
    _selectedMonth = widget.initialMonth;
  }

  static const _monthShortNames = [
    'Jan', 'Feb', 'Mar', 'Apr',
    'May', 'Jun', 'Jul', 'Aug',
    'Sep', 'Oct', 'Nov', 'Dec'
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        width: 360,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.calendar, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  'Select Due Month & Year',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 16),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(LucideIcons.chevronLeft, size: 18),
                    onPressed: () => setState(() => _year--),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Previous Year',
                  ),
                  Text(
                    '$_year',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.chevronRight, size: 18),
                    onPressed: () => setState(() => _year++),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Next Year',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: 12,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.45,
              ),
              itemBuilder: (context, index) {
                final monthNum = index + 1;
                final isSelected = _selectedMonth == monthNum;
                final isCurrent = DateTime.now().year == _year && DateTime.now().month == monthNum;

                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedMonth = monthNum;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : isCurrent
                              ? (isDark ? AppColors.primary.withValues(alpha: 0.2) : AppColors.primary.withValues(alpha: 0.1))
                              : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : isCurrent
                                ? AppColors.primary.withValues(alpha: 0.5)
                                : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                        width: isSelected || isCurrent ? 1.5 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _monthShortNames[index],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),

            Row(
              children: [
                TextButton.icon(
                  icon: const Icon(LucideIcons.rotateCcw, size: 12),
                  label: const Text('All Months', style: TextStyle(fontSize: 12)),
                  onPressed: () {
                    Navigator.of(context).pop({'year': null, 'month': null});
                  },
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: const Text('Cancel', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _selectedMonth != null
                      ? () => Navigator.of(context).pop({'year': _year, 'month': _selectedMonth})
                      : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  child: const Text('Apply', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AllReportsTabState extends ConsumerState<_AllReportsTab>
    with AutomaticKeepAliveClientMixin {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  final List<String> _recentSearches = [];
  int? _dueMonth;
  int? _dueYear;
  DateTime? _uploadStartDate;
  DateTime? _uploadEndDate;
  int? _expiringDaysFilter;

  @override
  bool get wantKeepAlive => true;

  void _openWhatsAppReminder(ProjectDocumentModel doc, {bool sendDocumentAlso = false}) {
    WhatsAppReminderDialog.show(
      context,
      doc: doc,
      dueDate: _getDocDueDate(doc),
      sendDocumentAlso: sendDocumentAlso,
    );
  }

  @override
  void initState() {
    super.initState();
    _loadRecentSearches();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(documentListProvider.notifier).loadDocuments();
      }
    });
  }

  Future<void> _loadRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('admin_doc_recent_searches');
      if (saved != null && mounted) {
        setState(() {
          _recentSearches.clear();
          _recentSearches.addAll(saved);
        });
      }
    } catch (_) {}
  }

  Future<void> _saveRecentSearches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('admin_doc_recent_searches', _recentSearches);
    } catch (_) {}
  }

  void _addRecentSearch(String term) {
    final clean = term.trim();
    if (clean.length < 2) return;
    setState(() {
      _recentSearches.remove(clean);
      _recentSearches.insert(0, clean);
      if (_recentSearches.length > 8) {
        _recentSearches.removeLast();
      }
    });
    _saveRecentSearches();
  }

  void _clearRecentSearches() async {
    setState(() {
      _recentSearches.clear();
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('admin_doc_recent_searches');
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final clean = q.trim();
      if (clean.length >= 2) {
        _addRecentSearch(clean);
      }
      ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(searchQuery: q));
      ref.read(documentListProvider.notifier).loadDocuments();
    });
  }

  void _applyFilter({int? Function()? typeId, String? status}) {
    ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
      documentTypeId: typeId,
      status: status,
    ));
    ref.read(documentListProvider.notifier).loadDocuments();
  }

  void _pickMonthYear() async {
    final res = await showDialog<Map<String, int?>>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _MonthYearPickerDialog(
        initialYear: _dueYear ?? DateTime.now().year,
        initialMonth: _dueMonth,
      ),
    );

    if (res != null) {
      final y = res['year'];
      final m = res['month'];
      setState(() {
        _dueYear = y;
        _dueMonth = m;
        _uploadStartDate = null;
        _uploadEndDate = null;
      });
      ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
        month: () => m,
        year: () => y,
        dateFrom: () => null,
        dateTo: () => null,
      ));
      ref.read(documentListProvider.notifier).loadDocuments();
    }
  }

  void _pickCustomDateRange() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    DateTime? tempStart = _uploadStartDate;
    DateTime? tempEnd = _uploadEndDate;

    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Select Date Range', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: tempStart ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2050),
                      );
                      if (d != null) setDialogState(() => tempStart = d);
                    },
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text(tempStart != null ? 'Start: ${DateFormat('dd MMM yyyy').format(tempStart!)}' : 'Select Start Date'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: tempEnd ?? tempStart ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2050),
                      );
                      if (d != null) setDialogState(() => tempEnd = d);
                    },
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text(tempEnd != null ? 'End: ${DateFormat('dd MMM yyyy').format(tempEnd!)}' : 'Select End Date'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                FilledButton(
                  onPressed: () {
                    if (tempStart != null && tempEnd != null) {
                      Navigator.pop(ctx, true);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select both Start and End dates')));
                    }
                  },
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    if (res == true && tempStart != null && tempEnd != null) {
      if (tempStart!.isAfter(tempEnd!)) {
        final t = tempStart;
        tempStart = tempEnd;
        tempEnd = t;
      }
      setState(() {
        _uploadStartDate = tempStart;
        _uploadEndDate = tempEnd;
        _dueMonth = null;
        _dueYear = null;
      });
      final fStr = DateFormat('yyyy-MM-dd').format(tempStart!);
      final tStr = DateFormat('yyyy-MM-dd').format(tempEnd!);
      ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
        month: () => null,
        year: () => null,
        dateFrom: () => fStr,
        dateTo: () => tStr,
      ));
      ref.read(documentListProvider.notifier).loadDocuments();
    }
  }

  DateTime? _getDocDueDate(ProjectDocumentModel doc) {
    // 1. Authoritative normalized expiry date from SQLite
    if (doc.expiryDate != null) return doc.expiryDate;

    // 2. Fallback to canonical parsed date from extracted data if not yet backfilled
    final ext = doc.extractedData;
    if (ext.isEmpty) return null;

    final priorityKeys = [
      'due_date',
      'अगले सत्यापन का दिनांक',
      'next_verification_date',
      'next_date',
      'valid_upto',
      'valid_till',
      'expiry_date',
    ];

    for (final k in priorityKeys) {
      if (ext.containsKey(k) && ext[k] != null) {
        final dt = _tryParseDateString(ext[k].toString());
        if (dt != null) return dt;
      }
    }

    return null;
  }

  DateTime? _tryParseDateString(String str) {
    str = str.trim();
    if (str.isEmpty || str.toLowerCase() == 'not found') return null;

    final iso = DateTime.tryParse(str);
    if (iso != null) return iso;

    final formats = [
      DateFormat('dd MMM yyyy'),
      DateFormat('d MMM yyyy'),
      DateFormat('dd MMMM yyyy'),
      DateFormat('d MMMM yyyy'),
      DateFormat('dd-MM-yyyy'),
      DateFormat('d-M-yyyy'),
      DateFormat('dd/MM/yyyy'),
      DateFormat('d/M/yyyy'),
      DateFormat('yyyy-MM-dd'),
      DateFormat('yyyy/MM/dd'),
      DateFormat('MMM yyyy'),
    ];

    for (final f in formats) {
      try {
        return f.parse(str);
      } catch (_) {}
    }

    final m = RegExp(r'(\d{1,2})?\s*([A-Za-z]{3,9})\s*(\d{4})').firstMatch(str);
    if (m != null) {
      final monthStr = m.group(2)!.toLowerCase();
      final year = int.tryParse(m.group(3)!);
      final day = int.tryParse(m.group(1) ?? '1') ?? 1;
      const mDict = {
        'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
        'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
        'january': 1, 'february': 2, 'march': 3, 'april': 4, 'june': 6,
        'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11, 'december': 12,
      };
      final mNum = mDict[monthStr];
      if (mNum != null && year != null) {
        return DateTime(year, mNum, day);
      }
    }

    final mDigits = RegExp(r'(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})').firstMatch(str);
    if (mDigits != null) {
      final d = int.tryParse(mDigits.group(1)!);
      final m = int.tryParse(mDigits.group(2)!);
      var y = int.tryParse(mDigits.group(3)!);
      if (y != null && y < 100) y += 2000;
      if (d != null && m != null && y != null && m >= 1 && m <= 12) {
        return DateTime(y, m, d);
      }
    }

    return null;
  }

  String _getFieldValue(ProjectDocumentModel doc, List<String> candidateKeys) {
    final ext = doc.extractedData;
    for (final k in candidateKeys) {
      if (ext.containsKey(k) && ext[k] != null) {
        final val = ext[k].toString().trim();
        if (val.isNotEmpty && val.toLowerCase() != 'not found') return val;
      }
    }
    for (final e in ext.entries) {
      for (final k in candidateKeys) {
        if (e.key.toLowerCase().contains(k.toLowerCase())) {
          final val = e.value?.toString().trim() ?? '';
          if (val.isNotEmpty && val.toLowerCase() != 'not found') return val;
        }
      }
    }
    return '-';
  }

  String? _findPresetLabel(String key) {
    final clean = key.trim().toLowerCase();
    for (final p in kDocumentFieldPresets) {
      if (p.key.toLowerCase() == clean) return p.label;
    }
    const aliasMap = {
      'doc_date': 'दिनांक',
      'date': 'दिनांक',
      'dete': 'दिनांक',
      'kramank': 'क्रमांक',
      'paper_number': 'क्रमांक',
      'serial_no': 'क्रमांक',
      'application_no': 'आवेदन क्रमांक',
      'lma_number': 'आवेदन क्रमांक',
      'lma': 'आवेदन क्रमांक',
      'applicant_name': 'नाम प्रस्तुतकर्ता',
      'name': 'नाम प्रस्तुतकर्ता',
      'address': 'पता',
      'adress': 'पता',
      'pata': 'पता',
      'make': 'कम्पनी का नाम (मेक)',
      'company_name': 'कम्पनी का नाम (मेक)',
      'capacity_max': 'अधिकतम (मैट्रिक टन में)',
      'capacity': 'अधिकतम (मैट्रिक टन में)',
      'verification_fee': 'सत्यापन शुल्क',
      'other_fee': 'अन्य शुल्क',
      'total_amount': 'कुल जमा रु.',
      'total_fee': 'कुल जमा रु.',
      'payer_name': 'भुगतानकर्ता का नाम',
      'next_verification_date': 'अगले सत्यापन का दिनांक',
      'due_date': 'अगले सत्यापन का दिनांक',
      'seal_number': 'मोहर संख्या',
      'officer_name': 'अधिकारी का नाम',
      'description': 'विवरण (Description)',
    };
    return aliasMap[clean];
  }

  String _formatKeyToLabel(String key) {
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  String _guessFieldType(String key, dynamic value) {
    final k = key.toLowerCase();
    if (k.contains('date') || k.contains('दिनांक') || k.contains('तारीख')) return 'date';
    if (k.contains('fee') || k.contains('amount') || k.contains('capacity') || k.contains('रुपए') || k.contains('रु') || k.contains('टन')) return 'decimal';
    if (k.contains('kramank') || k.contains('क्रमांक') || k.contains('number') || k.contains('serial')) return 'alphanumeric';
    if (value is num) return 'number';
    return 'text';
  }

  List<_PdfColumn> _buildDynamicPdfColumns(List<ProjectDocumentModel> docs) {
    final orderedFields = <String, ({String label, String key, String type})>{};

    // 1. Gather all schema fields preserving order from document schema
    for (final doc in docs) {
      for (final f in doc.fieldsSchema) {
        if (!orderedFields.containsKey(f.fieldKey)) {
          orderedFields[f.fieldKey] = (
            label: f.fieldLabel.trim().isNotEmpty ? f.fieldLabel : f.fieldKey,
            key: f.fieldKey,
            type: f.fieldType,
          );
        }
      }
    }

    // 2. Also check if active filter document type has fields from extractionFieldsFamily
    final filter = ref.read(documentFilterProvider);
    if (filter.documentTypeId != null) {
      final typeFields = ref.read(extractionFieldsFamily(filter.documentTypeId!)).asData?.value ?? [];
      for (final f in typeFields) {
        if (!orderedFields.containsKey(f.fieldKey)) {
          orderedFields[f.fieldKey] = (
            label: f.fieldLabel.trim().isNotEmpty ? f.fieldLabel : f.fieldKey,
            key: f.fieldKey,
            type: f.fieldType,
          );
        }
      }
    }

    // 3. Discover any extra keys present in doc.extractedData across docs
    for (final doc in docs) {
      for (final entry in doc.extractedData.entries) {
        final key = entry.key;
        if (key.startsWith('_') || key == 'raw_text' || key == 'confidence_scores') continue;
        if (!orderedFields.containsKey(key)) {
          final presetLabel = _findPresetLabel(key);
          final label = presetLabel ?? _formatKeyToLabel(key);
          final type = _guessFieldType(key, entry.value);
          orderedFields[key] = (label: label, key: key, type: type);
        }
      }
    }

    final List<_PdfColumn> columns = [];

    // Column 0: Always S.No. (क्र.सं.)
    columns.add(_PdfColumn(
      label: 'क्र.सं.',
      key: '_sno',
      getter: (_, i) => '${i + 1}',
      alignment: pw.Alignment.center,
      flex: 0.6,
    ));

    bool hasDescriptionColumn = false;

    // Add all discovered / configured fields dynamically
    for (final entry in orderedFields.values) {
      final k = entry.key.toLowerCase();
      final l = entry.label.toLowerCase();
      if (k.contains('desc') || l.contains('विवरण') || k == 'details' || k == 'remarks') {
        hasDescriptionColumn = true;
      }

      pw.Alignment align = pw.Alignment.centerLeft;
      double flex = 2.0;

      if (entry.type == 'date' || entry.type == 'datetime' || k.contains('date') || k.contains('दिनांक') || k.contains('due')) {
        align = pw.Alignment.center;
        flex = 1.3;
      } else if (entry.type == 'number' || entry.type == 'decimal' || entry.type == 'currency' ||
                 k.contains('kramank') || k.contains('क्रमांक') || k.contains('fee') || k.contains('amount') ||
                 k.contains('capacity') || k.contains('अधिकतम') || k.contains('टन') || k.contains('seal')) {
        align = pw.Alignment.center;
        flex = 1.2;
      } else if (k.contains('application') || k.contains('आवेदन')) {
        align = pw.Alignment.center;
        flex = 1.8;
      } else if (k.contains('name') || k.contains('नाम') || k.contains('firm') || k.contains('make') || k.contains('मेक') || k.contains('officer') || k.contains('अधिकारी')) {
        align = pw.Alignment.centerLeft;
        flex = 2.2;
      } else if (k.contains('address') || k.contains('पता')) {
        align = pw.Alignment.centerLeft;
        flex = 2.4;
      }

      columns.add(_PdfColumn(
        label: entry.label,
        key: entry.key,
        alignment: align,
        flex: flex,
        getter: (doc, _) {
          if (k.contains('due') || k.contains('अगले सत्यापन') || k.contains('next_verification')) {
            final d = _getDocDueDate(doc);
            if (d != null) return DateFormat('dd MMM yyyy').format(d);
          }
          return _getFieldValue(doc, [entry.key, entry.label]);
        },
      ));
    }

    // Always ensure a Description / विवरण column is present as requested by the user
    if (!hasDescriptionColumn) {
      columns.add(_PdfColumn(
        label: 'विवरण (Description)',
        key: '_description',
        alignment: pw.Alignment.centerLeft,
        flex: 2.2,
        getter: (doc, _) {
          final val = _getFieldValue(doc, ['description', 'details', 'remarks', 'विवरण', 'notes', 'machine', 'equipment']);
          if (val != '-' && val.isNotEmpty) return val;
          if (doc.title.isNotEmpty && doc.title != doc.docUniqueId) return doc.title;
          return '-';
        },
      ));
    }

    return columns;
  }

  Future<void> _exportMonthlyCsv(List<ProjectDocumentModel> docs) async {
    if (docs.isEmpty) {
      _showSnack('No documents available to export for the selected filter.', isError: true);
      return;
    }

    _showSnack('Generating CSV report...');

    try {
      final List<_PdfColumn> columns = _buildDynamicPdfColumns(docs);
      final rows = <List<dynamic>>[];

      final monthStr = _dueMonth != null
          ? DateFormat('MMMM yyyy').format(DateTime(_dueYear ?? DateTime.now().year, _dueMonth!))
          : 'All Records';

      rows.add(['Documents Report - $monthStr']);
      rows.add(['Generated on: ${DateFormat('dd-MM-yyyy hh:mm a').format(DateTime.now())}']);
      rows.add([]);

      // Header row
      rows.add(columns.map((c) => c.label).toList());

      // Data rows
      for (int i = 0; i < docs.length; i++) {
        final doc = docs[i];
        rows.add(columns.map((c) => c.getter(doc, i)).toList());
      }

      // Summary row
      rows.add([]);
      rows.add(['Total Records: ${docs.length}']);

      // Prepend UTF-8 BOM so Excel opens Devanagari Hindi characters seamlessly
      final csvString = '\uFEFF${rows.map((r) => r.map((c) => '"${c.toString().replaceAll('"', '""')}"').join(',')).join('\r\n')}';

      final cleanMonthStr = _dueMonth != null
          ? DateFormat('MMM_yyyy').format(DateTime(_dueYear ?? DateTime.now().year, _dueMonth!))
          : DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

      final dir = await DocumentStorageService.instance.getDownloadsDirectory();
      final file = File('${dir.path}/Documents_Report_$cleanMonthStr.csv');
      await file.writeAsString(csvString);

      if (!mounted) return;

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(LucideIcons.checkCircle, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'CSV saved to Downloads: ${file.path.split(Platform.pathSeparator).last}',
                  style: const TextStyle(fontSize: 12),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF107C41),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () async {
              try {
                if (Platform.isWindows) {
                  await Process.run('cmd', ['/c', 'start', '', file.path], runInShell: true);
                } else {
                  final uri = Uri.file(file.path);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri);
                  }
                }
              } catch (_) {
                if (Platform.isWindows) {
                  await Process.run('explorer.exe', ['/select,', file.path]);
                }
              }
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('CSV export failed: $e', isError: true);
    }
  }

  Future<void> _exportMonthlyPdf(List<ProjectDocumentModel> docs, {bool isDownload = false}) async {
    if (docs.isEmpty) {
      _showSnack('No documents available to export for the selected filter.', isError: true);
      return;
    }

    _showSnack(isDownload ? 'Saving PDF to Downloads...' : 'Generating PDF for print...');

    try {
      final pdf = pw.Document();

      pw.Font? hindiFont;
      try {
        final fontData = await rootBundle.load('assets/fonts/NotoSansDevanagari-Regular.ttf');
        hindiFont = pw.Font.ttf(fontData);
      } catch (e) {
        debugPrint('Offline Devanagari font load failed, trying online fallback: $e');
        try {
          hindiFont = await PdfGoogleFonts.notoSansDevanagariRegular();
        } catch (_) {}
      }

      final fontNormal = pw.Font.helvetica();
      final fontBold = pw.Font.helveticaBold();
      final fontFallbacks = [if (hindiFont != null) hindiFont];

      final List<_PdfColumn> columns = _buildDynamicPdfColumns(docs);
      final int colCount = columns.length;

      // Dynamic page orientation: A4 Landscape when columns > 6, otherwise Portrait
      final bool isLandscape = colCount > 6;
      final pageFormat = isLandscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;

      // Dynamic font size and padding based on number of columns
      final double headerFontSize = colCount > 10 ? 6.5 : (colCount > 7 ? 7.5 : 8.5);
      final double cellFontSize = colCount > 10 ? 6.0 : (colCount > 7 ? 7.0 : 8.0);
      final double cellPadH = colCount > 10 ? 3.0 : (colCount > 7 ? 4.0 : 5.0);
      final double cellPadV = colCount > 10 ? 3.0 : (colCount > 7 ? 3.5 : 4.5);
      final double headerHeight = colCount > 10 ? 22 : 25;

      final Map<int, pw.TableColumnWidth> colWidths = {};
      for (int i = 0; i < columns.length; i++) {
        colWidths[i] = pw.FlexColumnWidth(columns[i].flex);
      }

      final Map<int, pw.Alignment> cellAlignments = {};
      for (int i = 0; i < columns.length; i++) {
        cellAlignments[i] = columns[i].alignment;
      }

      final monthStr = _dueMonth != null
          ? DateFormat('MMMM yyyy').format(DateTime(_dueYear ?? DateTime.now().year, _dueMonth!))
          : 'All Records';

      pdf.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          margin: pw.EdgeInsets.symmetric(horizontal: isLandscape ? 14 : 18, vertical: 14),
          header: (pw.Context context) {
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF8FAFC),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                border: pw.Border.all(color: const PdfColor.fromInt(0xFFE2E8F0), width: 1),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'VERIFICATION & COMPLIANCE REGISTER / सत्यापन रजिस्टर',
                          style: pw.TextStyle(
                            font: fontBold,
                            fontSize: 11,
                            color: const PdfColor.fromInt(0xFF0F294A),
                            fontFallback: fontFallbacks,
                          ),
                        ),
                        pw.SizedBox(height: 1.5),
                        pw.Text(
                          'Office Verification Records & Monthly Compliance Register',
                          style: pw.TextStyle(
                            font: fontNormal,
                            fontSize: 7.0,
                            color: const PdfColor.fromInt(0xFF64748B),
                            fontFallback: fontFallbacks,
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      // Filter Tag
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                        decoration: pw.BoxDecoration(
                          color: const PdfColor.fromInt(0xFFEFF6FF),
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          border: pw.Border.all(color: const PdfColor.fromInt(0xFFBFDBFE), width: 0.8),
                        ),
                        child: pw.RichText(
                          text: pw.TextSpan(
                            children: [
                              pw.TextSpan(
                                text: 'Period: ',
                                style: pw.TextStyle(font: fontBold, fontSize: 7.5, color: const PdfColor.fromInt(0xFF1E40AF), fontFallback: fontFallbacks),
                              ),
                              pw.TextSpan(
                                text: monthStr,
                                style: pw.TextStyle(font: fontNormal, fontSize: 7.5, color: const PdfColor.fromInt(0xFF1E3A8A), fontFallback: fontFallbacks),
                              ),
                            ],
                          ),
                        ),
                      ),
                      pw.SizedBox(width: 6),
                      // Total Records Tag
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                        decoration: pw.BoxDecoration(
                          color: const PdfColor.fromInt(0xFFECFDF5),
                          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          border: pw.Border.all(color: const PdfColor.fromInt(0xFFA7F3D0), width: 0.8),
                        ),
                        child: pw.RichText(
                          text: pw.TextSpan(
                            children: [
                              pw.TextSpan(
                                text: 'Total: ',
                                style: pw.TextStyle(font: fontBold, fontSize: 7.5, color: const PdfColor.fromInt(0xFF065F46), fontFallback: fontFallbacks),
                              ),
                              pw.TextSpan(
                                text: '${docs.length}',
                                style: pw.TextStyle(font: fontBold, fontSize: 7.5, color: const PdfColor.fromInt(0xFF047857), fontFallback: fontFallbacks),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
          footer: (pw.Context context) {
            return pw.Container(
              margin: const pw.EdgeInsets.only(top: 8),
              padding: const pw.EdgeInsets.only(top: 5),
              decoration: const pw.BoxDecoration(
                border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD5E1), width: 0.7)),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'ApexDesk Document Management System  |  Confidential Records',
                    style: pw.TextStyle(font: fontNormal, fontSize: 7.0, color: const PdfColor.fromInt(0xFF64748B), fontFallback: fontFallbacks),
                  ),
                  pw.Text(
                    'Printed: ${DateFormat('dd MMM yyyy, HH:mm').format(DateTime.now())}  |  Page ${context.pageNumber} of ${context.pagesCount}',
                    style: pw.TextStyle(font: fontBold, fontSize: 7.0, color: const PdfColor.fromInt(0xFF475569), fontFallback: fontFallbacks),
                  ),
                ],
              ),
            );
          },
          build: (pw.Context context) {
            return [
              pw.TableHelper.fromTextArray(
                headers: columns.map((c) => c.label).toList(),
                data: List<List<String>>.generate(docs.length, (rowIndex) {
                  final doc = docs[rowIndex];
                  return columns.map((c) => c.getter(doc, rowIndex)).toList();
                }),
                columnWidths: colWidths,
                cellAlignments: cellAlignments,
                headerAlignment: pw.Alignment.center,
                headerHeight: headerHeight,
                border: pw.TableBorder.all(color: const PdfColor.fromInt(0xFFCBD5E1), width: 0.6),
                headerStyle: pw.TextStyle(
                  font: fontBold,
                  fontSize: headerFontSize,
                  color: PdfColors.white,
                  fontFallback: fontFallbacks,
                ),
                headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF1E3A8A)),
                cellStyle: pw.TextStyle(
                  font: fontNormal,
                  fontSize: cellFontSize,
                  fontFallback: fontFallbacks,
                ),
                cellPadding: pw.EdgeInsets.symmetric(horizontal: cellPadH, vertical: cellPadV),
                rowDecoration: const pw.BoxDecoration(color: PdfColors.white),
                oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF8FAFC)),
              ),
            ];
          },
        ),
      );

      final safeTag = _dueMonth != null
          ? DateFormat('MMM_yyyy').format(DateTime(_dueYear ?? DateTime.now().year, _dueMonth!))
          : 'All';

      final pdfBytes = await pdf.save();

      if (isDownload) {
        final timeStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
        final reportFileName = 'Verification_Register_${safeTag}_$timeStr.pdf';
        await DocumentStorageService.instance.saveDownloadFile(reportFileName, pdfBytes);

        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.checkCircle, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'PDF saved to Downloads: $reportFileName',
                    style: const TextStyle(fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF107C41),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Open Folder',
              textColor: Colors.white,
              onPressed: () => DocumentStorageService.instance.openFolderInExplorer(DocumentFolderType.downloads),
            ),
          ),
        );
      } else {
        await Printing.layoutPdf(
          onLayout: (format) async => pdfBytes,
          name: 'Report_$safeTag.pdf',
        );
      }
    } catch (e) {
      _showSnack('PDF print error: $e', isError: true);
    }
  }

  void _openView(ProjectDocumentModel doc) => showDialog(
    context: context,
    barrierDismissible: true,
    useRootNavigator: true,
    builder: (_) => _DocumentViewModal(doc: doc),
  );

  void _openEdit(ProjectDocumentModel doc) => showDialog(
    context: context,
    useRootNavigator: true,
    builder: (_) => _EditDataModal(doc: doc),
  );

  Future<void> _handleReprocess(ProjectDocumentModel doc) async {
    _showSnack('Reprocessing "${doc.title}" with current schema...');
    final updated = await ref.read(documentListProvider.notifier).reprocessDoc(doc.id);
    if (mounted) {
      _showSnack(updated != null ? 'Reprocessing completed successfully!' : 'Reprocessing failed.', isError: updated == null);
    }
  }

  void _confirmDelete(ProjectDocumentModel doc) => showDialog(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Delete Document?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      content: Text(
        'Are you sure you want to permanently delete this document?\n\n"${doc.title}" (${doc.docUniqueId})\n\nThis will remove the original file and all extracted data.',
        style: const TextStyle(fontSize: 13, height: 1.5),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (Navigator.of(ctx, rootNavigator: true).canPop()) {
              Navigator.of(ctx, rootNavigator: true).pop();
            }
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () async {
            if (Navigator.of(ctx, rootNavigator: true).canPop()) {
              Navigator.of(ctx, rootNavigator: true).pop();
            }
            final ok = await ref.read(documentListProvider.notifier).deleteDoc(doc.id);
            if (mounted) _showSnack(ok ? 'Document deleted.' : 'Delete failed.', isError: !ok);
          },
          child: const Text('Delete Document'),
        ),
      ],
    ),
  );

  void _showActionPopup(ProjectDocumentModel doc) {
    debugPrint('DOCUMENT CARD DOUBLE TAP: ${doc.id}');
    debugPrint('ACTION POPUP OPEN: ${doc.id}');
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: true,
      useRootNavigator: true,
      builder: (ctx) => _DocumentActionPopup(
        doc: doc,
        isDark: Theme.of(context).brightness == Brightness.dark,
        onView: () {
          Navigator.of(ctx).pop();
          _openView(doc);
        },
        onEdit: () {
          Navigator.of(ctx).pop();
          _openEdit(doc);
        },
        onReprocess: () {
          Navigator.of(ctx).pop();
          _handleReprocess(doc);
        },
        onDownload: () {
          Navigator.of(ctx).pop();
          _download(doc);
        },
        onShare: () {
          Navigator.of(ctx).pop();
          _openWhatsAppReminder(doc);
        },
        onMultipleSelection: () {
          Navigator.of(ctx).pop();
          ref.read(documentSelectionProvider.notifier).enterSelectionMode(doc.id);
          _showSnack('Selection Mode activated. Document selected.');
        },
        onTogglePending: () async {
          Navigator.of(ctx).pop();
          final updated = await DocumentService().togglePending(doc.id, isPending: !doc.isPending);
          if (mounted) {
            if (updated != null) {
              ref.read(documentListProvider.notifier).loadDocuments();
              _showSnack(updated.isPending ? 'Marked as Pending' : 'Removed from Pending');
            } else {
              _showSnack('Failed to update Pending status.', isError: true);
            }
          }
        },
        onDelete: () {
          Navigator.of(ctx).pop();
          _confirmDelete(doc);
        },
      ),
    );
  }

  void _confirmBulkDelete(Set<int> selectedIds) {
    final totalCount = selectedIds.length;
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Delete $totalCount documents?', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: Text(
          'Are you sure you want to permanently delete the $totalCount selected document(s)?\n\nThis will remove the original files and all extracted data.',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.of(ctx, rootNavigator: true).canPop()) {
                Navigator.of(ctx, rootNavigator: true).pop();
              }
            },
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              if (Navigator.of(ctx, rootNavigator: true).canPop()) {
                Navigator.of(ctx, rootNavigator: true).pop();
              }
              final result = await ref.read(documentListProvider.notifier).bulkDeleteDocs(selectedIds.toList());
              ref.read(documentSelectionProvider.notifier).exitSelectionMode();
              final deletedCount = (result['deleted_count'] as int?) ?? 0;
              final skipped = (result['skipped_active_ids'] as List<dynamic>?) ?? [];
              if (mounted) {
                if (skipped.isNotEmpty) {
                  _showSnack('$deletedCount document(s) deleted. ${skipped.length} active document(s) was skipped.');
                } else if (deletedCount > 0) {
                  _showSnack('Deleted $deletedCount document(s) successfully.');
                } else {
                  _showSnack('No eligible documents were deleted.', isError: true);
                }
              }
            },
            child: Text('Delete $totalCount'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSelectAll() async {
    final selectionState = ref.read(documentSelectionProvider);
    final filters = ref.read(documentFilterProvider);
    final allIds = await ref.read(documentServiceProvider).getFilteredDocumentIds(
      documentTypeId: filters.documentTypeId,
      status: filters.status,
      search: filters.searchQuery,
      dateType: filters.dateType,
      month: filters.month,
      year: filters.year,
      dateFrom: filters.dateFrom,
      dateTo: filters.dateTo,
      expiringDays: filters.expiringDays,
    );
    if (allIds.isEmpty) return;

    if (selectionState.selectedIds.length == allIds.length && allIds.every((id) => selectionState.selectedIds.contains(id))) {
      ref.read(documentSelectionProvider.notifier).clearSelection();
    } else {
      ref.read(documentSelectionProvider.notifier).selectAll(allIds);
    }
  }

  Future<void> _handleReplace(ProjectDocumentModel doc) async {
    try {
      final r = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'tiff', 'bmp', 'webp'],
      );
      if (r.isEmpty) return;
      final f = r.first;
      Uint8List? b = await f.readAsBytes();

      _showSnack('Replacing document & re-processing...');
      final updated = await ref.read(documentListProvider.notifier).replaceDoc(
        docId: doc.id, fileBytes: b, filename: f.name,
      );
      if (mounted) _showSnack(updated != null ? 'Document replaced!' : 'Replace failed.', isError: updated == null);
    } catch (e) {
      if (mounted) _showSnack('Error: $e', isError: true);
    }
  }

  Future<void> _download(ProjectDocumentModel doc) => _downloadAndSaveDoc(context, doc);

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? AppColors.error : AppColors.success,
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(documentListProvider);
    final filter = ref.watch(documentFilterProvider);
    final typesAsync = ref.watch(documentTypesProvider);
    final queueState = ref.watch(batchUploadQueueProvider);
    final selectionState = ref.watch(documentSelectionProvider);

    return Column(children: [
      // ── Top Search Bar & Filters ──
      Container(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
        child: Column(children: [
          // Compact Circular Pill Search bar at the very top with Refresh
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _onSearch,
                  onSubmitted: (v) {
                    _addRecentSearch(v);
                    _onSearch(v);
                  },
                  style: const TextStyle(fontSize: 12),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search documents by name, ID, date, or any extracted field...',
                    hintStyle: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                    prefixIcon: const Icon(LucideIcons.search, size: 15, color: AppColors.primary),
                    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 32),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 13),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              _searchCtrl.clear();
                              _onSearch('');
                            },
                          )
                        : null,
                    suffixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 32),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide(
                        color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFCBD5E1),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: BorderSide(
                        color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFCBD5E1),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFCBD5E1),
                  ),
                ),
                child: IconButton(
                  icon: const Icon(LucideIcons.refreshCw, size: 14, color: AppColors.primary),
                  tooltip: 'Refresh Documents',
                  padding: const EdgeInsets.all(7),
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => ref.read(documentListProvider.notifier).loadDocuments(),
                ),
              ),
            ],
          ),

          // Recent searches compact row
          if (_recentSearches.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(children: [
              Text(
                'Recent: ',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppColors.textSecondaryDark : const Color(0xFF94A3B8),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _recentSearches.map((s) => GestureDetector(
                      onTap: () {
                        _searchCtrl.text = s;
                        _onSearch(s);
                      },
                      child: Container(
                        margin: const EdgeInsets.only(right: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          s,
                          style: TextStyle(
                            fontSize: 10,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textPrimaryLight,
                          ),
                        ),
                      ),
                    )).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Clear All button on the far right
              InkWell(
                onTap: _clearRecentSearches,
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.trash2, size: 10, color: AppColors.error.withValues(alpha: 0.8)),
                      const SizedBox(width: 3),
                      Text(
                        'Clear All',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.error.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ]),
          ],

          const SizedBox(height: 8),

          // Compact filter line
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final s in ['All', 'Needs Review', 'Processing', 'Completed', 'Failed', 'Pending', 'Cancelled']) ...[
              _FilterChip(
                label: s, isSelected: filter.status.toLowerCase() == s.toLowerCase(),
                color: s == 'Completed' ? AppColors.success : s == 'Needs Review' ? AppColors.warning : s == 'Processing' ? AppColors.info : s == 'Failed' ? AppColors.error : s == 'Pending' ? const Color(0xFFF59E0B) : s == 'Cancelled' ? const Color(0xFF64748B) : AppColors.primary,
                isDark: isDark,
                onTap: () => _applyFilter(status: s),
              ),
              const SizedBox(width: 6),
            ],
            // Quick WhatsApp Expiry Filter Chip
            _FilterChip(
              label: '⏰ Expiring Soon (7 Days)',
              isSelected: filter.expiringDays == 7,
              color: const Color(0xFFF59E0B),
              isDark: isDark,
              onTap: () {
                final newDays = filter.expiringDays == 7 ? null : 7;
                setState(() {
                  _expiringDaysFilter = newDays;
                });
                ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
                  expiringDays: () => newDays,
                ));
                ref.read(documentListProvider.notifier).loadDocuments();
              },
            ),
            const SizedBox(width: 6),
            const SizedBox(width: 4),

            // Document Type popup dropdown (smooth circular rounded border radius, opens strictly downwards)
            typesAsync.maybeWhen(
              data: (types) {
                final selectedType = types.where((t) => t.id == filter.documentTypeId).firstOrNull;
                final displayLabel = selectedType != null ? selectedType.name : 'Type: All';

                return Theme(
                  data: Theme.of(context).copyWith(
                    popupMenuTheme: PopupMenuThemeData(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFE2E8F0),
                          width: 1.2,
                        ),
                      ),
                      elevation: 10,
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      surfaceTintColor: Colors.transparent,
                    ),
                  ),
                  child: PopupMenuButton<int>(
                    position: PopupMenuPosition.under,
                    offset: const Offset(0, 6),
                    tooltip: 'Filter by Document Type',
                    onSelected: (v) => _applyFilter(typeId: () => v == -1 ? null : v),
                    itemBuilder: (ctx) => [
                      PopupMenuItem<int>(
                        value: -1,
                        height: 38,
                        padding: EdgeInsets.zero,
                        child: ApexMenuHoverTile(
                          label: 'Type: All',
                          icon: LucideIcons.files,
                          isDark: isDark,
                          isSelected: filter.documentTypeId == null,
                          trailing: filter.documentTypeId == null
                              ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
                              : null,
                        ),
                      ),
                      const PopupMenuDivider(height: 8),
                      ...types.map((t) {
                        final isSelected = filter.documentTypeId == t.id;
                        return PopupMenuItem<int>(
                          value: t.id,
                          height: 38,
                          padding: EdgeInsets.zero,
                          child: ApexMenuHoverTile(
                            label: t.name,
                            icon: LucideIcons.fileText,
                            isDark: isDark,
                            isSelected: isSelected,
                            trailing: isSelected
                                ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
                                : null,
                          ),
                        );
                      }),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: filter.documentTypeId != null
                            ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: filter.documentTypeId != null
                              ? AppColors.primary.withValues(alpha: 0.4)
                              : (isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
                          width: 1.1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.filter,
                            size: 12,
                            color: filter.documentTypeId != null
                                ? AppColors.primary
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            displayLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: filter.documentTypeId != null ? FontWeight.w600 : FontWeight.normal,
                              color: filter.documentTypeId != null
                                  ? AppColors.primary
                                  : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.chevronDown,
                            size: 12,
                            color: filter.documentTypeId != null
                                ? AppColors.primary
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
              orElse: () => const SizedBox(),
            ),
            const SizedBox(width: 8),

            // Month + Year Due Date Picker Button
            Container(
              decoration: BoxDecoration(
                color: _dueMonth != null
                    ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _dueMonth != null
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : (isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
                  width: 1.1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: _pickMonthYear,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.calendar,
                            size: 13,
                            color: _dueMonth != null
                                ? AppColors.primary
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _dueMonth != null
                                ? 'Due: ${DateFormat('MMM yyyy').format(DateTime(_dueYear ?? DateTime.now().year, _dueMonth!))}'
                                : 'Date',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: _dueMonth != null ? FontWeight.bold : FontWeight.w500,
                              color: _dueMonth != null
                                  ? AppColors.primary
                                  : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            LucideIcons.chevronDown,
                            size: 12,
                            color: _dueMonth != null
                                ? AppColors.primary
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_dueMonth != null) ...[
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _dueMonth = null;
                          _dueYear = null;
                        });
                        ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
                          month: () => null,
                          year: () => null,
                        ));
                        ref.read(documentListProvider.notifier).loadDocuments();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          LucideIcons.x,
                          size: 12,
                          color: _dueMonth != null
                              ? AppColors.primary
                              : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Custom Range Date Picker Button
            Container(
              decoration: BoxDecoration(
                color: _uploadStartDate != null
                    ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                    : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: _uploadStartDate != null
                      ? AppColors.primary.withValues(alpha: 0.5)
                      : (isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
                  width: 1.1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    onTap: _pickCustomDateRange,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            LucideIcons.calendarRange,
                            size: 13,
                            color: _uploadStartDate != null
                                ? AppColors.primary
                                : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _uploadStartDate != null && _uploadEndDate != null
                                ? '${DateFormat('dd MMM').format(_uploadStartDate!)} - ${DateFormat('dd MMM').format(_uploadEndDate!)}'
                                : 'Custom Dates',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: _uploadStartDate != null ? FontWeight.bold : FontWeight.w500,
                              color: _uploadStartDate != null
                                  ? AppColors.primary
                                  : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_uploadStartDate != null) ...[
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _uploadStartDate = null;
                          _uploadEndDate = null;
                        });
                        ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
                          dateFrom: () => null,
                          dateTo: () => null,
                        ));
                        ref.read(documentListProvider.notifier).loadDocuments();
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          LucideIcons.x,
                          size: 12,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),

            // Print / Export PDF & CSV Buttons
            Builder(builder: (context) {
              final filteredForPdf = state.documents.where((doc) {
                if (_dueMonth != null) {
                  final dueDate = _getDocDueDate(doc);
                  if (dueDate == null) return false;
                  if (dueDate.month != _dueMonth) return false;
                  if (_dueYear != null && dueDate.year != _dueYear) return false;
                }
                if (_uploadStartDate != null && _uploadEndDate != null) {
                  final uploadDate = doc.createdAt;
                  if (uploadDate == null) return false;
                  final start = DateTime(_uploadStartDate!.year, _uploadStartDate!.month, _uploadStartDate!.day);
                  final end = DateTime(_uploadEndDate!.year, _uploadEndDate!.month, _uploadEndDate!.day, 23, 59, 59);
                  if (uploadDate.isBefore(start) || uploadDate.isAfter(end)) return false;
                }
                return true;
              }).toList();

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Print Button
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1),
                        width: 1.1,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _exportMonthlyPdf(filteredForPdf, isDownload: false),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.printer,
                                size: 12,
                                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _dueMonth != null
                                    ? 'Print (${DateFormat('MMM').format(DateTime(2000, _dueMonth!))})'
                                    : 'Print',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),


                  const SizedBox(width: 8),

                  // CSV Export Button
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1),
                        width: 1.1,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _exportMonthlyCsv(filteredForPdf),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FaIcon(
                                FontAwesomeIcons.fileExcel,
                                size: 12,
                                color: const Color(0xFF107C41),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _dueMonth != null
                                    ? 'CSV (${DateFormat('MMM').format(DateTime(2000, _dueMonth!))})'
                                    : 'CSV',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ])),
        ]),
      ),

      // ── Server-authoritative Document Counts & Statistics Header ──
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0))),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(LucideIcons.fileText, size: 14, color: AppColors.primary),
                const SizedBox(width: 8),
                Text(
                  (_searchCtrl.text.isNotEmpty || _dueMonth != null || _uploadStartDate != null || filter.status != 'All' || filter.documentTypeId != null || filter.expiringDays != null)
                      ? 'Showing ${state.documents.length} of ${state.filteredTotal} Documents'
                      : 'Total Documents: ${state.totalCount}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  ),
                ),
                if ((_searchCtrl.text.isNotEmpty || _dueMonth != null || _uploadStartDate != null || filter.status != 'All' || filter.documentTypeId != null || filter.expiringDays != null)) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Total: ${state.totalCount}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.primary),
                    ),
                  ),
                ],
              ],
            ),
            Text(
              'Status: ${state.completedCount} Done · ${state.needsReviewCount} Review · ${state.failedCount} Failed',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),

      // ── Live Background Upload & Processing Banner ──
      if (queueState.hasActiveOrPending)
        Container(
          margin: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? AppColors.primary.withValues(alpha: 0.3) : const Color(0xFFBBF7D0),
            ),
          ),
          child: Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Background Upload in Progress: ${queueState.completedCount} of ${queueState.totalCount} completed',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF166534),
                      ),
                    ),
                    if (queueState.activeIndex >= 0 && queueState.activeIndex < queueState.items.length) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Processing: ${queueState.items[queueState.activeIndex].filename} (${queueState.items[queueState.activeIndex].step.label})...',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : const Color(0xFF15803D),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (queueState.activeIndex >= 0 && queueState.activeIndex < queueState.items.length)
                TextButton.icon(
                  icon: const Icon(LucideIcons.circleX, size: 13, color: AppColors.error),
                  label: const Text('Cancel Current', style: TextStyle(fontSize: 11, color: AppColors.error)),
                  onPressed: () => ref.read(batchUploadQueueProvider.notifier).cancelItem(queueState.items[queueState.activeIndex].id),
                ),
              if (widget.onGoToUploadTab != null) ...[
                const SizedBox(width: 6),
                FilledButton.tonal(
                  onPressed: widget.onGoToUploadTab,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('View Queue', style: TextStyle(fontSize: 11)),
                ),
              ],
            ],
          ),
        ),

      // ── Selection Mode Toolbar ──
      if (selectionState.isSelectionMode)
        _SelectionToolbar(
          selectedCount: selectionState.selectedIds.length,
          isAllSelected: (state.filteredTotal > 0 && selectionState.selectedIds.length >= state.filteredTotal) ||
              (state.documents.isNotEmpty && state.documents.every((d) => selectionState.isSelected(d.id))),
          isDark: isDark,
          onSelectAll: _handleSelectAll,
          onBulkDelete: () => _confirmBulkDelete(selectionState.selectedIds),
          onCancel: () => ref.read(documentSelectionProvider.notifier).exitSelectionMode(),
        ),

      // ── Document List ──
      Expanded(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : () {
                final filteredDocs = state.documents;

                if (filteredDocs.isEmpty) {
                  return _EmptyState(
                    isDark: isDark,
                    hasSearch: _searchCtrl.text.isNotEmpty || _dueMonth != null || _expiringDaysFilter != null || _uploadStartDate != null,
                  );
                }

                // ── Build grouped list with date separators ──
                final now = DateTime.now();
                final todayDate   = DateTime(now.year, now.month, now.day);
                final yesterdayDate = todayDate.subtract(const Duration(days: 1));

                String dateLabel(DateTime dt) {
                  final d = DateTime(dt.year, dt.month, dt.day);
                  if (d == todayDate) return 'Today';
                  if (d == yesterdayDate) return 'Yesterday';
                  return DateFormat('dd MMM yyyy').format(d);
                }

                // Build a flat list: [header?, card, header?, card, ...]
                final List<dynamic> listItems = []; // String = date header, ProjectDocumentModel = card
                String? lastLabel;
                for (final doc in filteredDocs) {
                  final label = doc.createdAt != null
                      ? dateLabel(doc.createdAt!.toLocal())
                      : null;
                  if (label != null && label != lastLabel) {
                    listItems.add(label);   // date separator
                    lastLabel = label;
                  }
                  listItems.add(doc);
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  itemCount: listItems.length,
                  itemBuilder: (_, i) {
                    final item = listItems[i];

                    // ── Date Separator ──
                    if (item is String) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Divider(
                                thickness: 1,
                                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                                  ),
                                ),
                                child: Text(
                                  item,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Divider(
                                thickness: 1,
                                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    // ── Document Card ──
                    final doc = item as ProjectDocumentModel;
                    final isSelected = selectionState.isSelected(doc.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _DocumentCard(
                        doc: doc,
                        searchQuery: _searchCtrl.text.trim(),
                        isDark: isDark,
                        isSelectionMode: selectionState.isSelectionMode,
                        isSelected: isSelected,
                        onSelectChanged: (_) {
                          ref.read(documentSelectionProvider.notifier).toggle(doc.id);
                        },
                        onDoubleTap: () => _showActionPopup(doc),
                        onView: () => _openView(doc),
                        onEdit: () => _openEdit(doc),
                        onReprocess: () => _handleReprocess(doc),
                        onReplace: () => _handleReplace(doc),
                        onDownload: () => _download(doc),
                        onDelete: () => _confirmDelete(doc),
                        onWhatsAppReminder: (sendDoc) => _openWhatsAppReminder(doc, sendDocumentAlso: sendDoc),
                        onFollowup: () async {
                          final updated = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => DocumentFollowupDialog(
                              doc: doc,
                              onSaved: () {
                                ref.read(documentListProvider.notifier).loadDocuments();
                              },
                            ),
                          );
                          if (updated == true) {
                            ref.read(documentListProvider.notifier).loadDocuments();
                          }
                        },
                      ),
                    );
                  },
                );
              }(),
      ),
    ]);
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.isSelected, required this.color, required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isAll = label.toLowerCase() == 'all';
    final chipBg = isSelected
        ? (isAll
            ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0))
            : color.withValues(alpha: isDark ? 0.12 : 0.04))
        : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9));
    final chipBorder = isSelected
        ? (isAll
            ? (isDark ? Colors.white38 : const Color(0xFF94A3B8))
            : color.withValues(alpha: isDark ? 0.55 : 0.38))
        : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0));
    final chipTextColor = isSelected
        ? (isAll
            ? (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)
            : (isDark ? Colors.white : color))
        : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: chipBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: chipBorder, width: 1.0),
        ),
        child: Text(label, style: TextStyle(
          fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: chipTextColor,
        )),
      ),
    );
  }
}

class _DocumentCard extends StatefulWidget {
  final ProjectDocumentModel doc;
  final String searchQuery;
  final bool isDark;
  final bool isSelectionMode;
  final bool isSelected;
  final ValueChanged<bool?>? onSelectChanged;
  final VoidCallback? onDoubleTap;
  final VoidCallback onView, onEdit, onReprocess, onReplace, onDownload, onDelete;
  final void Function(bool sendDoc)? onWhatsAppReminder;
  final VoidCallback onFollowup;

  const _DocumentCard({
    required this.doc,
    required this.searchQuery,
    required this.isDark,
    this.isSelectionMode = false,
    this.isSelected = false,
    this.onSelectChanged,
    this.onDoubleTap,
    required this.onView,
    required this.onEdit,
    required this.onReprocess,
    required this.onReplace,
    required this.onDownload,
    required this.onDelete,
    required this.onWhatsAppReminder,
    required this.onFollowup,
  });

  @override
  State<_DocumentCard> createState() => _DocumentCardState();
}

class _DocumentCardState extends State<_DocumentCard> {
  DateTime? _lastPointerDownTime;
  Offset? _lastPointerDownPosition;
  bool _firstClickWasUp = false;
  bool _isClickingFollowup = false;

  void _onPointerDown(PointerDownEvent event) {
    if (_isClickingFollowup) {
      _isClickingFollowup = false;
      return;
    }
    if (event.buttons == kSecondaryMouseButton) {
      if (widget.isSelectionMode) {
        widget.onSelectChanged?.call(!widget.isSelected);
      } else {
        widget.onDoubleTap?.call();
      }
      return;
    }
    if (event.buttons != kPrimaryMouseButton) return;
    final now = DateTime.now();
    debugPrint('CARD POINTER DOWN: docId=${widget.doc.id}');

    final isDouble = _lastPointerDownTime != null &&
        _firstClickWasUp &&
        now.difference(_lastPointerDownTime!) <= const Duration(milliseconds: 500) &&
        _lastPointerDownPosition != null &&
        (event.position - _lastPointerDownPosition!).distance <= 50.0;

    if (isDouble) {
      _lastPointerDownTime = null;
      _lastPointerDownPosition = null;
      _firstClickWasUp = false;
      debugPrint('CARD DOUBLE CLICK DETECTED: docId=${widget.doc.id}');
      if (widget.isSelectionMode) {
        widget.onSelectChanged?.call(!widget.isSelected);
      } else {
        widget.onDoubleTap?.call();
      }
    } else {
      _lastPointerDownTime = now;
      _lastPointerDownPosition = event.position;
      _firstClickWasUp = false;
      if (widget.isSelectionMode) {
        widget.onSelectChanged?.call(!widget.isSelected);
      }
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    debugPrint('CARD POINTER UP: docId=${widget.doc.id}');
    if (_lastPointerDownTime != null) {
      _firstClickWasUp = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = widget.doc;
    final extracted = doc.extractedData;
    final fields = doc.fieldsSchema;
    final isDark = widget.isDark;
    final isSelectionMode = widget.isSelectionMode;
    final isSelected = widget.isSelected;

    return MouseRegion(
      cursor: isSelectionMode ? SystemMouseCursors.click : MouseCursor.defer,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: _cardDecor(isDark, isSelected: isSelectionMode && isSelected),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Checkbox ONLY in Selection Mode
          if (isSelectionMode) ...[
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 18, right: 4),
              child: Checkbox(
                value: isSelected,
                onChanged: widget.onSelectChanged,
                activeColor: AppColors.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],

          // Document Content Area (Clickable / Double-clickable covers entire surface)
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerUp: _onPointerUp,
              child: Container(
                color: Colors.transparent,
                padding: EdgeInsets.fromLTRB(isSelectionMode ? 4 : 12, 12, 8, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Thumbnail icon
                  Container(
                    width: 48, height: 58,
                    decoration: BoxDecoration(
                      color: (doc.isPdf ? const Color(0xFFEF4444) : AppColors.primary).withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(doc.isPdf ? LucideIcons.fileText : LucideIcons.image,
                        color: doc.isPdf ? const Color(0xFFEF4444) : AppColors.primary, size: 20),
                      const SizedBox(height: 3),
                      Text(doc.isPdf ? 'PDF' : 'IMG',
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold,
                          color: doc.isPdf ? const Color(0xFFEF4444) : AppColors.primary)),
                    ]),
                  ),
                  const SizedBox(width: 12),

                  // Main content
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text(
                          doc.title,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _FollowUpBtn(
                        doc: doc,
                        isDark: isDark,
                        onPointerDown: () => _isClickingFollowup = true,
                        onTap: widget.onFollowup,
                      ),
                      const SizedBox(width: 6),
                      if (doc.createdAt != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.clock,
                                size: 10,
                                color: isDark ? AppColors.textSecondaryDark : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                DateFormat('hh:mm a').format(doc.createdAt!.toLocal()),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.textSecondaryDark : const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      _StatusBadge(doc.status),
                      if (doc.isPending) ...[
                        const SizedBox(width: 6),
                        const _PendingBadge(),
                      ],
                    ]),
                    const SizedBox(height: 3),
                    // Metadata
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(doc.documentTypeName,
                          style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.primary)),
                      ),
                      const SizedBox(width: 8),
                      Text(doc.docUniqueId,
                        style: TextStyle(fontSize: 10, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                          fontFamily: 'monospace')),
                      const SizedBox(width: 8),
                      Text('·  ${doc.formattedFileSize}',
                        style: TextStyle(fontSize: 10, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                      if (doc.documentDate != null) ...[
                        const SizedBox(width: 8),
                        Text('·  Doc: ${DateFormat('dd MMM yyyy').format(doc.documentDate!)}',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                      ],
                      if (doc.createdAt != null) ...[
                        const SizedBox(width: 8),
                        Text('·  Uploaded: ${DateFormat('dd MMM yyyy').format(doc.createdAt!.toLocal())}',
                          style: TextStyle(fontSize: 10, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                      ],
                    ]),
                    const SizedBox(height: 8),

                    // Dynamic extracted field chips with optional confidence and search query highlighting
                    if (extracted.isNotEmpty) Wrap(spacing: 6, runSpacing: 5, children: [
                      for (final field in fields.isNotEmpty ? fields : <ExtractionFieldModel>[]) ...[
                        if (extracted.containsKey(field.fieldKey) && '${extracted[field.fieldKey]}' != 'Not found')
                          _FieldChip(
                            label: field.fieldLabel,
                            value: '${extracted[field.fieldKey]}',
                            confidence: doc.confidenceFor(field.fieldKey),
                            highlightQuery: widget.searchQuery,
                            isDark: isDark,
                          ),
                      ],
                      if (fields.isEmpty) for (final e in extracted.entries.where((e) => !e.key.startsWith('_') && e.key != 'description' && e.key != 'notes').take(5))
                        _FieldChip(
                          label: e.key,
                          value: '${e.value}',
                          confidence: doc.confidenceFor(e.key),
                          highlightQuery: widget.searchQuery,
                          isDark: isDark,
                        ),
                    ]),

                    if (doc.status == 'Failed' && doc.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Error: ${doc.errorMessage}',
                          style: const TextStyle(fontSize: 11, color: AppColors.error),
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                  ])),
                ]),
              ),
            ),
          ),

          // Actions
          if (!isSelectionMode)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 8, bottom: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _ActionBtn(LucideIcons.eye, 'View Document', AppColors.primary, widget.onView),
                  _ActionBtn(LucideIcons.edit2, 'Edit Extracted Data', AppColors.warning, widget.onEdit),
                  _ActionBtn(LucideIcons.refreshCw, 'Replace Document', AppColors.secondary, widget.onReplace),
                  _ActionBtn(LucideIcons.download, 'Download', AppColors.success, widget.onDownload),
                  _ActionBtn(
                    FontAwesomeIcons.whatsapp,
                    'WhatsApp Expiry Reminder',
                    const Color(0xFF25D366),
                    () => widget.onWhatsAppReminder?.call(false),
                  ),
                  _ActionBtn(LucideIcons.trash2, 'Delete', AppColors.error, widget.onDelete),
                ],
              ),
            ),
        ]),
      ),
    );
  }
}

class _FieldChip extends StatelessWidget {
  final String label, value;
  final double? confidence;
  final String highlightQuery;
  final bool isDark;
  const _FieldChip({
    required this.label,
    required this.value,
    this.confidence,
    this.highlightQuery = '',
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final query = highlightQuery.trim().toLowerCase();
    final isMatch = query.isNotEmpty && (label.toLowerCase().contains(query) || value.toLowerCase().contains(query));

    int? daysLeft;
    final isDueField = label.contains('अगले सत्यापन') ||
        label.toLowerCase().contains('due') ||
        label.toLowerCase().contains('expiry');
    if (isDueField && value.trim().isNotEmpty && value.toLowerCase() != 'not found') {
      DateTime? dt = DateTime.tryParse(value.trim());
      if (dt == null) {
        try {
          dt = DateFormat('dd MMM yyyy').parse(value.trim());
        } catch (_) {
          try {
            dt = DateFormat('d MMM yyyy').parse(value.trim());
          } catch (_) {}
        }
      }
      if (dt != null) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final due = DateTime(dt.year, dt.month, dt.day);
        daysLeft = due.difference(today).inDays;
      }
    }

    final isUrgent = daysLeft != null && daysLeft <= 7 && daysLeft >= 0;

    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isMatch
            ? (isDark ? const Color(0xFF3B2F0B) : const Color(0xFFFEF9C3))
            : isUrgent
                ? (isDark ? const Color(0xFF2E1C07) : const Color(0xFFFFFBEB))
                : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isMatch
              ? (isDark ? const Color(0xFFCA8A04) : const Color(0xFFFACC15))
              : isUrgent
                  ? const Color(0xFFF59E0B)
                  : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
          width: isUrgent ? 1.2 : 1.0,
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$label: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                color: isDark ? AppColors.textSecondaryDark : const Color(0xFF64748B))),
              TextSpan(text: value, style: TextStyle(fontSize: 11, fontWeight: isMatch || isUrgent ? FontWeight.bold : FontWeight.w600,
                color: isMatch ? (isDark ? const Color(0xFFFDE047) : const Color(0xFF854D0E)) : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight))),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (daysLeft != null) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
            decoration: BoxDecoration(
              color: (daysLeft < 0
                      ? AppColors.error
                      : daysLeft <= 7
                          ? const Color(0xFFF59E0B)
                          : AppColors.primary)
                  .withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              daysLeft < 0
                  ? '⚠️ समय समाप्त'
                  : daysLeft == 0
                      ? '🚨 आज ही देय!'
                      : daysLeft == 1
                          ? '⚠️ कल देय'
                          : '⚠️ $daysLeft दिन शेष',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: daysLeft < 0
                    ? AppColors.error
                    : daysLeft <= 7
                        ? const Color(0xFFF59E0B)
                        : AppColors.primary,
              ),
            ),
          ),
        ],
        if (confidence != null && confidence! > 0) ...[
          const SizedBox(width: 4),
          _ConfidenceBadge(confidence!),
        ],
      ]),
    );
  }
}

class _ConfidenceBadge extends StatelessWidget {
  final double confidence;
  const _ConfidenceBadge(this.confidence);

  @override
  Widget build(BuildContext context) {
    final pct = (confidence * 100).round();
    final isLow = confidence < 0.70;
    final color = isLow ? AppColors.warning : AppColors.success;

    return Tooltip(
      message: 'Extraction Confidence: $pct%',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (isLow) ...[
            Icon(LucideIcons.alertTriangle, size: 8, color: color),
            const SizedBox(width: 2),
          ],
          Text('$pct%', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: color)),
        ]),
      ),
    );
  }
}

class _PendingBadge extends StatelessWidget {
  const _PendingBadge();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF92400E) : const Color(0xFFFCD34D),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LucideIcons.hourglass,
            size: 10,
            color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
          ),
          const SizedBox(width: 4),
          Text(
            'Pending',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final dynamic icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  const _ActionBtn(this.icon, this.tooltip, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: icon is IconData
            ? Icon(icon as IconData, size: 14, color: color)
            : FaIcon(icon, size: 14, color: color),
      ),
    ),
  );
}

class _SelectionToolbar extends StatelessWidget {
  final int selectedCount;
  final bool isAllSelected;
  final bool isDark;
  final VoidCallback onSelectAll;
  final VoidCallback onBulkDelete;
  final VoidCallback onCancel;

  const _SelectionToolbar({
    required this.selectedCount,
    required this.isAllSelected,
    required this.isDark,
    required this.onSelectAll,
    required this.onBulkDelete,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? AppColors.primary.withValues(alpha: 0.3) : const Color(0xFFCBD5E1);

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 4, 18, 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.checkCheck, size: 13, color: AppColors.primary),
                const SizedBox(width: 6),
                Text(
                  '$selectedCount Selected',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          TextButton.icon(
            icon: Icon(isAllSelected ? LucideIcons.squareX : LucideIcons.checkSquare, size: 14),
            label: Text(
              isAllSelected ? 'Deselect All' : 'Select All',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            onPressed: onSelectAll,
          ),
          const Spacer(),
          if (selectedCount > 0) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(LucideIcons.trash2, size: 13),
              label: Text(
                'Delete ($selectedCount)',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              onPressed: onBulkDelete,
            ),
            const SizedBox(width: 10),
          ],
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: onCancel,
            child: const Text('Cancel', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _DocumentActionPopup extends StatelessWidget {
  final ProjectDocumentModel doc;
  final bool isDark;
  final VoidCallback onView;
  final VoidCallback onEdit;
  final VoidCallback onReprocess;
  final VoidCallback onDownload;
  final VoidCallback onShare;
  final VoidCallback onMultipleSelection;
  final VoidCallback onTogglePending;
  final VoidCallback onDelete;

  const _DocumentActionPopup({
    required this.doc,
    required this.isDark,
    required this.onView,
    required this.onEdit,
    required this.onReprocess,
    required this.onDownload,
    required this.onShare,
    required this.onMultipleSelection,
    required this.onTogglePending,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE2E8F0);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 580),
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(LucideIcons.sparkles, size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Choose an action',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        doc.title.isNotEmpty ? doc.title : doc.originalFilename,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 18),
                  splashRadius: 18,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 14,
              alignment: WrapAlignment.center,
              children: [
                _PopupActionTile(
                  icon: LucideIcons.eye,
                  label: 'View',
                  color: AppColors.primary,
                  isDark: isDark,
                  onTap: onView,
                ),
                _PopupActionTile(
                  icon: LucideIcons.edit2,
                  label: 'Edit',
                  color: AppColors.warning,
                  isDark: isDark,
                  onTap: onEdit,
                ),
                _PopupActionTile(
                  icon: LucideIcons.refreshCw,
                  label: 'Reprocess',
                  color: AppColors.secondary,
                  isDark: isDark,
                  onTap: onReprocess,
                ),
                _PopupActionTile(
                  icon: LucideIcons.download,
                  label: 'Download',
                  color: AppColors.success,
                  isDark: isDark,
                  onTap: onDownload,
                ),
                _PopupActionTile(
                  icon: FontAwesomeIcons.whatsapp,
                  label: 'Share',
                  color: const Color(0xFF25D366),
                  isDark: isDark,
                  isFontAwesome: true,
                  onTap: onShare,
                ),
                _PopupActionTile(
                  icon: LucideIcons.listChecks,
                  label: 'Multiple Selection',
                  color: const Color(0xFF6366F1),
                  isDark: isDark,
                  onTap: onMultipleSelection,
                ),
                _PopupActionTile(
                  icon: LucideIcons.hourglass,
                  label: doc.isPending ? 'Remove Pending' : 'Mark Pending',
                  color: const Color(0xFFF59E0B),
                  isDark: isDark,
                  onTap: onTogglePending,
                ),
                _PopupActionTile(
                  icon: LucideIcons.trash2,
                  label: 'Delete',
                  color: AppColors.error,
                  isDark: isDark,
                  onTap: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PopupActionTile extends StatefulWidget {
  final dynamic icon;
  final String label;
  final Color color;
  final bool isDark;
  final bool isFontAwesome;
  final VoidCallback onTap;

  const _PopupActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
    this.isFontAwesome = false,
    required this.onTap,
  });

  @override
  State<_PopupActionTile> createState() => _PopupActionTileState();
}

class _PopupActionTileState extends State<_PopupActionTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final bgTint = widget.color.withValues(alpha: _isHovered ? 0.22 : 0.12);
    final borderTint = widget.color.withValues(alpha: _isHovered ? 0.5 : 0.25);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 70,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: _isHovered ? widget.color.withValues(alpha: 0.05) : Colors.transparent,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: bgTint,
                  border: Border.all(color: borderTint, width: _isHovered ? 1.5 : 1),
                  boxShadow: _isHovered
                      ? [
                          BoxShadow(
                            color: widget.color.withValues(alpha: 0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          )
                        ]
                      : null,
                ),
                child: Center(
                  child: widget.isFontAwesome
                      ? FaIcon(widget.icon as FaIconData?, size: 18, color: widget.color)
                      : Icon(widget.icon as IconData, size: 20, color: widget.color),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: _isHovered ? FontWeight.w700 : FontWeight.w500,
                  color: widget.isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  decoration: _isHovered ? TextDecoration.underline : TextDecoration.none,
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge(this.status);

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status.toLowerCase()) {
      'completed' => (AppColors.success, LucideIcons.checkCircle),
      'needs review' => (AppColors.warning, LucideIcons.alertTriangle),
      'processing' => (AppColors.info, LucideIcons.loader),
      'cancelled' => (const Color(0xFF64748B), LucideIcons.ban),
      _ => (AppColors.error, LucideIcons.alertCircle),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 10, color: color),
        const SizedBox(width: 4),
        Text(status, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color)),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final bool isDark, hasSearch;
  const _EmptyState({required this.isDark, required this.hasSearch});

  @override
  Widget build(BuildContext context) {
    return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : const Color(0xFFF1F5F9),
          shape: BoxShape.circle,
        ),
        child: Icon(hasSearch ? LucideIcons.searchX : LucideIcons.fileQuestion,
          size: 36, color: isDark ? Colors.white30 : Colors.black26),
      ),
      const SizedBox(height: 14),
      Text(hasSearch ? 'No matching documents' : 'No documents yet',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold,
          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
      const SizedBox(height: 4),
      Text(hasSearch ? 'Try another name, ID, or search field.' : 'Upload your first document using the Upload tab.',
        style: TextStyle(fontSize: 12,
          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
    ]));
  }
}

// ─── Document View Modal (Professional Dual-Pane) ──────────────────────────

typedef _DocumentViewModal = DocumentViewModal;

class DocumentViewModal extends ConsumerStatefulWidget {
  final ProjectDocumentModel doc;
  final Uint8List? initialPreviewBytes;
  const DocumentViewModal({super.key, required this.doc, this.initialPreviewBytes});

  @override
  ConsumerState<DocumentViewModal> createState() => _DocumentViewModalState();
}

class _DocumentViewModalState extends ConsumerState<_DocumentViewModal> {
  final TransformationController _transformCtrl = TransformationController();
  late ProjectDocumentModel _currentDoc;
  late Map<String, dynamic> _initialExtracted;
  late Map<String, dynamic> _currentExtracted;
  final Set<String> _manuallyEditedKeys = {};
  String? _editingFieldKey;
  final TextEditingController _inlineEditCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final ScrollController _descScrollCtrl = ScrollController();

  bool _isSaving = false;
  Uint8List? _docBytes;
  bool _loadingBytes = true;
  String? _loadError;
  int _currentPage = 0;
  int _pageCount = 1;
  static const double _minZoom = 0.5;
  static const double _maxZoom = 3.0;
  double _zoom = 1.0;
  double _baseGestureZoom = 1.0;
  bool _isPinchGestureActive = false;
  final ScrollController _horizontalPreviewScrollCtrl = ScrollController();
  bool _showOcr = false;
  String? _highlightedSource;
  List<Map<String, dynamic>> _ocrWords = [];
  int _ocrImgWidth = 0;
  int _ocrImgHeight = 0;
  bool _enableSelectableOverlay = true;
  int? _selectedPageIndex;
  final Map<int, List<Map<String, dynamic>>> _pageOcrWords = {};
  final Map<int, Size> _pageDimensions = {};
  final FocusNode _previewFocusNode = FocusNode();
  final ScrollController _previewScrollCtrl = ScrollController();
  final Map<int, Uint8List> _pageBytesMap = {};
  final Set<int> _loadingPages = {};

  @override
  void initState() {
    super.initState();
    _currentDoc = widget.doc;
    _initialExtracted = Map<String, dynamic>.from(widget.doc.extractedData);
    _currentExtracted = Map<String, dynamic>.from(widget.doc.extractedData);
    _descCtrl.text = (_currentExtracted['description'] ?? _currentExtracted['notes'] ?? '').toString();
    _previewScrollCtrl.addListener(_onPreviewScroll);
    if (widget.initialPreviewBytes != null) {
      _pageBytesMap[0] = widget.initialPreviewBytes!;
      _docBytes = widget.initialPreviewBytes!;
      _loadingBytes = false;
    }
    _loadPageCount();
    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);
  }

  @override
  void dispose() {
    _selectedWordsNotifier.dispose();
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _previewScrollCtrl.removeListener(_onPreviewScroll);
    _previewScrollCtrl.dispose();
    _horizontalPreviewScrollCtrl.dispose();
    _previewFocusNode.dispose();
    _transformCtrl.dispose();
    _inlineEditCtrl.dispose();
    _descCtrl.dispose();
    _descScrollCtrl.dispose();
    super.dispose();
  }

  void _onPreviewScroll() {
    if (!_previewScrollCtrl.hasClients || _pageCount <= 1) return;
    final maxScroll = _previewScrollCtrl.position.maxScrollExtent;
    if (maxScroll > 0) {
      final progress = (_previewScrollCtrl.offset / maxScroll).clamp(0.0, 1.0);
      final page = (progress * (_pageCount - 1)).round().clamp(0, _pageCount - 1);
      if (page != _currentPage) {
        setState(() {
          _currentPage = page;
        });
      }
    }
  }

  void _scrollToPage(int page) {
    final clamped = page.clamp(0, _pageCount - 1);
    setState(() => _currentPage = clamped);
    if (_previewScrollCtrl.hasClients && _pageCount > 1) {
      final maxExtent = _previewScrollCtrl.position.maxScrollExtent;
      final target = (clamped / (_pageCount - 1)) * maxExtent;
      _previewScrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent &&
        (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) &&
        (event.logicalKey == LogicalKeyboardKey.keyC || event.physicalKey == PhysicalKeyboardKey.keyC)) {
      if (_selectedWordsNotifier.value.isNotEmpty) {
        _copySelectedText();
        return true;
      }
    }
    return false;
  }

  Future<void> _loadPageCount() async {
    try {
      final count = await DocumentService().getDocumentPageCount(_currentDoc.id);
      if (mounted) {
        setState(() {
          _pageCount = count > 0 ? count : 1;
        });
      }
      _loadAllPages();
      _loadOcrWords();
    } catch (e) {
      _loadAllPages();
      _loadOcrWords();
    }
  }

  Future<void> _loadAllPages() async {
    await _loadPageBytes(0);
    _loadOcrWordsForPage(0);
    if (_pageCount > 1) {
      for (int i = 1; i < _pageCount; i++) {
        _loadPageBytes(i);
        _loadOcrWordsForPage(i);
      }
    }
  }

  Future<void> _loadPageBytes(int page) async {
    if (_pageBytesMap.containsKey(page) || _loadingPages.contains(page)) return;
    if (mounted) {
      setState(() => _loadingPages.add(page));
    }
    try {
      final bytes = await DocumentService().downloadDocumentPreviewBytes(_currentDoc.id, page: page);
      if (mounted) {
        setState(() {
          _loadingPages.remove(page);
          if (bytes != null && bytes.isNotEmpty) {
            _pageBytesMap[page] = bytes;
            if (page == 0) {
              _docBytes = bytes;
              _loadingBytes = false;
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingPages.remove(page);
          if (page == 0 && _docBytes == null) {
            _loadError = e.toString();
            _loadingBytes = false;
          }
        });
      }
    }
  }

  Future<void> _loadOcrWordsForPage(int page) async {
    if (_pageOcrWords.containsKey(page)) return;
    try {
      final data = await DocumentService().getDocumentOcrWords(_currentDoc.id, page: page);
      if (mounted && data != null) {
        final words = (data['words'] as List?)?.map((w) => Map<String, dynamic>.from(w)).toList() ?? [];
        final w = (data['width'] as num?)?.toDouble() ?? 0.0;
        final h = (data['height'] as num?)?.toDouble() ?? 0.0;
        setState(() {
          _pageOcrWords[page] = words;
          if (w > 0 && h > 0) {
            _pageDimensions[page] = Size(w, h);
          }
          if (page == 0) {
            _ocrWords = words;
            _ocrImgWidth = w.toInt();
            _ocrImgHeight = h.toInt();
          }
        });
      }
    } catch (e) {
      debugPrint('Could not load OCR words for page $page: $e');
    }
  }

  Future<void> _loadOcrWords() async {
    await _loadOcrWordsForPage(_currentPage);
  }

  bool get _hasUnsavedChanges => !mapEquals(_currentExtracted, _initialExtracted);

  int get _unsavedCount {
    int count = 0;
    for (final e in _currentExtracted.entries) {
      if (_initialExtracted[e.key] != e.value) {
        count++;
      }
    }
    for (final k in _initialExtracted.keys) {
      if (!_currentExtracted.containsKey(k)) {
        count++;
      }
    }
    return count;
  }

  // ignore: unused_element
  Future<void> _loadFileBytes() async {
    await _loadPageBytes(_currentPage);
  }

  void _applyZoom(double targetZoom, {Offset? focalPoint}) {
    final oldZoom = _zoom;
    final clampedZoom = targetZoom.clamp(_minZoom, _maxZoom);
    if ((clampedZoom - oldZoom).abs() < 0.001) return;

    final ratio = clampedZoom / oldZoom;

    // Calculate vertical target scroll offset around focal point
    double? targetVOffset;
    if (_previewScrollCtrl.hasClients) {
      final currentVOffset = _previewScrollCtrl.offset;
      final focalY = focalPoint?.dy ?? (_previewScrollCtrl.position.viewportDimension / 2.0);
      targetVOffset = ((currentVOffset + focalY) * ratio - focalY);
    }

    // Calculate horizontal target scroll offset around focal point
    double? targetHOffset;
    if (_horizontalPreviewScrollCtrl.hasClients) {
      final currentHOffset = _horizontalPreviewScrollCtrl.offset;
      final focalX = focalPoint?.dx ?? (_horizontalPreviewScrollCtrl.position.viewportDimension / 2.0);
      targetHOffset = ((currentHOffset + focalX) * ratio - focalX);
    }

    setState(() {
      _zoom = clampedZoom;
    });

    // Reposition scroll offsets after layout update so maxScrollExtent reflects new content size
    if (targetVOffset != null || targetHOffset != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (targetVOffset != null && _previewScrollCtrl.hasClients) {
          final maxV = _previewScrollCtrl.position.maxScrollExtent;
          _previewScrollCtrl.jumpTo(targetVOffset.clamp(0.0, maxV));
        }
        if (targetHOffset != null && _horizontalPreviewScrollCtrl.hasClients) {
          final maxH = _horizontalPreviewScrollCtrl.position.maxScrollExtent;
          _horizontalPreviewScrollCtrl.jumpTo(targetHOffset.clamp(0.0, maxH));
        }
      });
    }
  }

  void _zoomIn() {
    _applyZoom((_zoom + 0.25).clamp(_minZoom, _maxZoom));
  }

  void _zoomOut() {
    _applyZoom((_zoom - 0.25).clamp(_minZoom, _maxZoom));
  }

  void _resetZoom() {
    _applyZoom(1.0);
  }

  void _startEditingField(String key, String currentValue) {
    setState(() {
      _editingFieldKey = key;
      _inlineEditCtrl.text = currentValue == 'Not found' ? '' : currentValue;
      _inlineEditCtrl.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _inlineEditCtrl.text.length,
      );
    });
  }

  void _applyInlineEdit(String key) {
    final newVal = _inlineEditCtrl.text.trim();
    setState(() {
      if (newVal.isEmpty) {
        _currentExtracted[key] = 'Not found';
      } else {
        _currentExtracted[key] = newVal;
      }
      _manuallyEditedKeys.add(key);
      _editingFieldKey = null;
    });
  }

  void _cancelInlineEdit() {
    setState(() {
      _editingFieldKey = null;
    });
  }

  void _revertField(String key) {
    setState(() {
      if (_initialExtracted.containsKey(key)) {
        _currentExtracted[key] = _initialExtracted[key];
      } else {
        _currentExtracted.remove(key);
      }
      _manuallyEditedKeys.remove(key);
      if (_editingFieldKey == key) {
        _editingFieldKey = null;
      }
    });
  }

  // ignore: unused_element
  Future<void> _showAddCustomFieldDialog() async {
    final keyCtrl = TextEditingController();
    final valCtrl = TextEditingController();

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(LucideIcons.plusCircle, size: 18, color: AppColors.primary),
              SizedBox(width: 8),
              Text('Add Custom Field', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: keyCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Field Name / Key',
                  hintText: 'e.g. PO Number, Driver Name',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: valCtrl,
                decoration: InputDecoration(
                  labelText: 'Extracted Value',
                  hintText: 'e.g. PO-890214',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (keyCtrl.text.trim().isNotEmpty) {
                  Navigator.of(ctx).pop(true);
                }
              },
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              child: const Text('Add Field'),
            ),
          ],
        );
      },
    );

    if (added == true && keyCtrl.text.trim().isNotEmpty) {
      final k = keyCtrl.text.trim();
      final v = valCtrl.text.trim().isEmpty ? 'Not found' : valCtrl.text.trim();
      setState(() {
        _currentExtracted[k] = v;
        _manuallyEditedKeys.add(k);
      });
    }
  }

  Future<bool> _saveChanges({bool closeOnSuccess = false}) async {
    if (_isSaving) return false;
    setState(() => _isSaving = true);

    final newStatus = _evaluateDocStatus(_currentDoc.fieldsSchema, _currentExtracted);

    try {
      final updated = await ref.read(documentListProvider.notifier).updateExtractedData(
        docId: _currentDoc.id,
        extractedData: _currentExtracted,
        status: newStatus,
      );

      if (mounted) {
        if (updated != null) {
          setState(() {
            _currentDoc = updated;
            _initialExtracted = Map<String, dynamic>.from(updated.extractedData);
            _currentExtracted = Map<String, dynamic>.from(updated.extractedData);
            _descCtrl.text = (_currentExtracted['description'] ?? _currentExtracted['notes'] ?? '').toString();
            _editingFieldKey = null;
            _isSaving = false;
          });

          final isComplete = newStatus == 'Completed';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(isComplete
                ? 'Document data saved! All fields complete — marked Completed.'
                : 'Document data saved! Some fields missing — marked Needs Review.'),
            backgroundColor: isComplete ? AppColors.success : AppColors.warning,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ));

          if (closeOnSuccess && Navigator.of(context, rootNavigator: true).canPop()) {
            Navigator.of(context, rootNavigator: true).pop();
          }
          return true;
        } else {
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Failed to save document data to database.'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ));
          return false;
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error saving changes: $e'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ));
      }
    }
    return false;
  }

  Future<bool> _handleCloseAttempt() async {
    if (!_hasUnsavedChanges) {
      return true;
    }

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: const [
              Icon(LucideIcons.alertTriangle, color: Color(0xFFF59E0B), size: 20),
              SizedBox(width: 8),
              Text('Unsaved Changes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Text(
            'Aapne $_unsavedCount field(s) edit ki hain jo abhi database me save nahi hui hain.\nKya aap exit karne se pehle save karna chahte hain?',
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('discard'),
              child: const Text('Discard & Close', style: TextStyle(color: Color(0xFFEF4444))),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancel'),
              child: const Text('Keep Editing'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(ctx).pop('save'),
              icon: const Icon(LucideIcons.save, size: 14),
              label: const Text('Save & Close'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            ),
          ],
        );
      },
    );

    if (result == 'save') {
      final ok = await _saveChanges(closeOnSuccess: true);
      return ok;
    } else if (result == 'discard') {
      return true;
    }
    return false;
  }

  String _getFieldLabel(String key) {
    final clean = key.trim().toLowerCase();
    for (final p in kDocumentFieldPresets) {
      if (p.key.toLowerCase() == clean) return p.label;
    }
    const aliasMap = {
      'doc_date': 'दिनांक',
      'date': 'दिनांक',
      'dete': 'दिनांक',
      'kramank': 'क्रमांक',
      'paper_number': 'क्रमांक',
      'serial_no': 'क्रमांक',
      'application_no': 'आवेदन क्रमांक',
      'lma_number': 'आवेदन क्रमांक',
      'lma': 'आवेदन क्रमांक',
      'applicant_name': 'नाम प्रस्तुतकर्ता',
      'name': 'नाम प्रस्तुतकर्ता',
      'address': 'पता',
      'adress': 'पता',
      'pata': 'पता',
      'make': 'कम्पनी का नाम (मेक)',
      'company_name': 'कम्पनी का नाम (मेक)',
      'capacity_max': 'अधिकतम (मैट्रिक टन में)',
      'capacity': 'अधिकतम (मैट्रिक टन में)',
      'verification_fee': 'सत्यापन शुल्क',
      'other_fee': 'अन्य शुल्क',
      'additional_fee': 'अतिरिक्त शुल्क',
      'total_amount': 'कुल जमा रु.',
      'total_fee': 'कुल जमा रु.',
      'payer_name': 'भुगतानकर्ता का नाम',
      'next_verification_date': 'अगले सत्यापन का दिनांक',
      'due_date': 'अगले सत्यापन का दिनांक',
      'seal_number': 'मोहर संख्या',
      'officer_name': 'अधिकारी का नाम',
      'tehsil': 'तहसील',
      'district': 'जिला',
      'treasury_receipt': 'कोषागार रसीद संख्या',
      'description': 'विवरण (Description)',
    };
    if (aliasMap.containsKey(clean)) return aliasMap[clean]!;
    return key
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  final ValueNotifier<Set<int>> _selectedWordsNotifier = ValueNotifier<Set<int>>({});
  Offset? _dragStartPos;

  void _showCopyToast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.checkCheck, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Copied: "$text"',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ],
      ),
      backgroundColor: const Color(0xFF2563EB),
      duration: const Duration(seconds: 2),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.only(bottom: 24, left: 24, right: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ));
  }

  List<Widget> _buildContinuousLineHighlights(
      double scaleX, double scaleY, List<Map<String, dynamic>> words, Set<int> selected) {
    if (selected.isEmpty || words.isEmpty) return const [];

    // Group selected words by line_id (or vertical proximity if line_id is missing)
    final Map<int, List<Map<String, dynamic>>> lineGroups = {};
    for (final idx in selected) {
      if (idx < 0 || idx >= words.length) continue;
      final w = words[idx];
      final lineId = (w['line_id'] as num?)?.toInt() ?? (((w['y'] as num).toDouble() / 8.0).round());
      lineGroups.putIfAbsent(lineId, () => []).add(w);
    }

    final List<Widget> highlightBars = [];
    for (final lineWords in lineGroups.values) {
      if (lineWords.isEmpty) continue;
      // Sort words in this line from left to right
      lineWords.sort((a, b) => ((a['x'] as num).toDouble()).compareTo((b['x'] as num).toDouble()));

      // Chunk adjacent words: if gap between words is > 22px, split into separate highlight boxes
      List<Map<String, dynamic>> segment = [];
      for (final w in lineWords) {
        if (segment.isEmpty) {
          segment.add(w);
        } else {
          final prev = segment.last;
          final prevRight = ((prev['x'] as num).toDouble() + (prev['w'] as num).toDouble()) * scaleX;
          final currentLeft = (w['x'] as num).toDouble() * scaleX;
          if ((currentLeft - prevRight) < 22.0) {
            segment.add(w);
          } else {
            _addHighlightBar(highlightBars, segment, scaleX, scaleY);
            segment = [w];
          }
        }
      }
      if (segment.isNotEmpty) {
        _addHighlightBar(highlightBars, segment, scaleX, scaleY);
      }
    }
    return highlightBars;
  }

  void _addHighlightBar(
      List<Widget> bars, List<Map<String, dynamic>> segment, double scaleX, double scaleY) {
    if (segment.isEmpty) return;
    double minX = double.infinity;
    double maxX = -double.infinity;
    double minY = double.infinity;
    double maxH = 0;

    for (final w in segment) {
      final wx = (w['x'] as num).toDouble() * scaleX;
      final wy = (w['y'] as num).toDouble() * scaleY;
      final ww = (w['w'] as num).toDouble() * scaleX;
      final wh = (w['h'] as num).toDouble() * scaleY;
      if (wx < minX) minX = wx;
      if (wx + ww > maxX) maxX = wx + ww;
      if (wy < minY) minY = wy;
      if (wh > maxH) maxH = wh;
    }

    bars.add(
      Positioned(
        left: minX - 1,
        top: minY - 1,
        width: (maxX - minX + 2).clamp(4.0, 3000.0),
        height: (maxH + 2).clamp(4.0, 150.0),
        child: IgnorePointer(
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }

  void _copySelectedText() {
    final selected = _selectedWordsNotifier.value;
    if (selected.isEmpty) return;
    final words = (_selectedPageIndex != null && _pageOcrWords.containsKey(_selectedPageIndex))
        ? _pageOcrWords[_selectedPageIndex]!
        : _ocrWords;
    if (words.isEmpty) return;

    final sortedIndices = selected.toList()
      ..sort((a, b) {
        final wa = words[a];
        final wb = words[b];
        final la = (wa['line_id'] as num?)?.toInt() ?? (((wa['y'] as num).toDouble() / 8.0).round());
        final lb = (wb['line_id'] as num?)?.toInt() ?? (((wb['y'] as num).toDouble() / 8.0).round());
        if (la != lb) return la.compareTo(lb);
        final xa = (wa['x'] as num).toDouble();
        final xb = (wb['x'] as num).toDouble();
        return xa.compareTo(xb);
      });
    final fullText = sortedIndices
        .map((i) => (words[i]['text'] as String? ?? '').trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    if (fullText.isNotEmpty) {
      final decodedText = LegacyHindiDecoder.decode(fullText);
      Clipboard.setData(ClipboardData(text: decodedText));
      _showCopyToast(decodedText);
    }
  }

  String _getFormattedOcrText() {
    if (_ocrWords.isNotEmpty) {
      final Map<int, List<Map<String, dynamic>>> lineGroups = {};
      for (final w in _ocrWords) {
        final lineId = (w['line_id'] as num?)?.toInt() ?? 0;
        lineGroups.putIfAbsent(lineId, () => []).add(w);
      }

      final sortedLineIds = lineGroups.keys.toList()..sort();
      final List<String> formattedLines = [];
      double? prevY;
      double? prevH;

      for (final lid in sortedLineIds) {
        final words = lineGroups[lid]!;
        words.sort((a, b) => ((a['x'] as num).toDouble()).compareTo((b['x'] as num).toDouble()));

        final lineStr = words.map((w) => (w['text'] as String? ?? '').trim()).where((s) => s.isNotEmpty).join(' ');
        if (lineStr.isEmpty) continue;

        final currentY = (words.first['y'] as num).toDouble();
        final currentH = (words.first['h'] as num).toDouble();

        if (prevY != null && prevH != null) {
          final gap = currentY - (prevY + prevH);
          if (gap > prevH * 0.70) {
            formattedLines.add('');
          }
        }

        formattedLines.add(lineStr);
        prevY = currentY;
        prevH = currentH;
      }
      return formattedLines.join('\n');
    }

    if (_currentDoc.rawOcrText.isNotEmpty) {
      return _currentDoc.rawOcrText;
    }
    return '(No OCR text extracted)';
  }

  Widget _buildDocumentPreview(bool isDark) {
    if (_loadingBytes && _pageBytesMap.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(height: 14),
            Text(
              'Loading high-res preview...',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      );
    }

    if (_loadError != null && _pageBytesMap.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.fileWarning, size: 36, color: isDark ? Colors.white38 : Colors.black38),
            const SizedBox(height: 10),
            Text('Preview unavailable', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
            const SizedBox(height: 4),
            Text(_loadError ?? 'Unable to render file stream.', style: TextStyle(fontSize: 11,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _downloadAndSaveDoc(context, _currentDoc),
              icon: const Icon(LucideIcons.download, size: 13),
              label: const Text('Download Original'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
            ),
          ],
        ),
      );
    }

    final hasDimensions = _ocrImgWidth > 0 && _ocrImgHeight > 0;
    final double docAspectRatio = hasDimensions
        ? (_ocrImgWidth / _ocrImgHeight)
        : (1241.0 / 1754.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final baseWidth = (availableWidth - 36).clamp(240.0, 1200.0);
        final renderedPageWidth = (baseWidth * _zoom).clamp(200.0, 3200.0);

        return Container(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
          child: Stack(
            children: [
              Listener(
                key: const ValueKey('preview_gesture_listener'),
                onPointerPanZoomStart: (PointerPanZoomStartEvent event) {
                  _baseGestureZoom = _zoom;
                  _isPinchGestureActive = false;
                },
                onPointerPanZoomUpdate: (PointerPanZoomUpdateEvent event) {
                  // Deadband to ensure regular 2-finger scroll/pan does not accidentally trigger zoom
                  if (!_isPinchGestureActive) {
                    if ((event.scale - 1.0).abs() > 0.015) {
                      _isPinchGestureActive = true;
                    }
                  }
                  if (_isPinchGestureActive) {
                    final targetZoom = (_baseGestureZoom * event.scale).clamp(_minZoom, _maxZoom);
                    _applyZoom(targetZoom, focalPoint: event.localPosition);
                  }
                },
                onPointerPanZoomEnd: (PointerPanZoomEndEvent event) {
                  _isPinchGestureActive = false;
                  _baseGestureZoom = _zoom;
                },
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
                    // Smooth zoom on Ctrl + Wheel / trackpad pinch emulation
                    final factor = 1.0 - (event.scrollDelta.dy * 0.0015);
                    final targetZoom = (_zoom * factor).clamp(_minZoom, _maxZoom);
                    _applyZoom(targetZoom, focalPoint: event.localPosition);
                  }
                },
                child: Scrollbar(
                  controller: _previewScrollCtrl,
                  thumbVisibility: true,
                  interactive: true,
                  child: SingleChildScrollView(
                    controller: _previewScrollCtrl,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                    child: SingleChildScrollView(
                      controller: _horizontalPreviewScrollCtrl,
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: List.generate(_pageCount, (index) {
                            final pageBytes = _pageBytesMap[index];
                            final isPageLoading = _loadingPages.contains(index);
                            final isCurrent = _currentPage == index;

                            return Container(
                              margin: EdgeInsets.only(bottom: index == _pageCount - 1 ? 40 : 24),
                              width: renderedPageWidth,
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: isDark ? 0.5 : 0.18),
                                    blurRadius: 18,
                                    offset: const Offset(0, 5),
                                  ),
                                ],
                                border: Border.all(
                                  color: isCurrent
                                      ? AppColors.primary.withValues(alpha: 0.7)
                                      : (isDark ? Colors.white12 : Colors.black12),
                                  width: isCurrent ? 2 : 1,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_pageCount > 1)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF0B1120)
                                            : const Color(0xFFF1F5F9),
                                        border: Border(
                                          bottom: BorderSide(
                                            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: isCurrent
                                                  ? AppColors.primary
                                                  : (isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.08)),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              'Page ${index + 1} of $_pageCount',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: isCurrent
                                                    ? Colors.white
                                                    : (isDark ? Colors.white70 : Colors.black87),
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          if (isPageLoading)
                                            const SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(strokeWidth: 1.5),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ClipRRect(
                                    borderRadius: BorderRadius.vertical(
                                      top: _pageCount > 1 ? Radius.zero : const Radius.circular(7),
                                      bottom: const Radius.circular(7),
                                    ),
                                    child: AspectRatio(
                                      aspectRatio: docAspectRatio,
                                      child: pageBytes != null
                                          ? Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                Image.memory(
                                                  pageBytes,
                                                  fit: BoxFit.fill,
                                                  filterQuality: FilterQuality.high,
                                                  errorBuilder: (ctx, _, __) => _buildPdfFallback(isDark),
                                                ),
                                                if (_enableSelectableOverlay)
                                                  LayoutBuilder(
                                                    builder: (context, constraints) {
                                                      final words = _pageOcrWords[index] ?? (index == 0 ? _ocrWords : <Map<String, dynamic>>[]);
                                                      Size pageSize = _pageDimensions[index] ?? (hasDimensions ? Size(_ocrImgWidth.toDouble(), _ocrImgHeight.toDouble()) : Size.zero);
                                                      if (pageSize.width <= 0 || pageSize.height <= 0) {
                                                        double maxX = 0;
                                                        double maxY = 0;
                                                        for (final w in words) {
                                                          final x = (w['x'] as num?)?.toDouble() ?? 0.0;
                                                          final y = (w['y'] as num?)?.toDouble() ?? 0.0;
                                                          final ww = (w['w'] as num?)?.toDouble() ?? 0.0;
                                                          final wh = (w['h'] as num?)?.toDouble() ?? 0.0;
                                                          if (x + ww > maxX) maxX = x + ww;
                                                          if (y + wh > maxY) maxY = y + wh;
                                                        }
                                                        if (maxX > 0 && maxY > 0) {
                                                          pageSize = Size(maxX * 1.05, maxY * 1.05);
                                                        } else {
                                                          pageSize = const Size(1241.0, 1754.0);
                                                        }
                                                      }

                                                      if (words.isEmpty || pageSize.width <= 0 || pageSize.height <= 0) {
                                                        return const SizedBox.shrink();
                                                      }

                                                      final renderW = constraints.maxWidth;
                                                      final renderH = constraints.maxHeight;
                                                      final scaleX = renderW / pageSize.width;
                                                      final scaleY = renderH / pageSize.height;

                                                      return MouseRegion(
                                                        cursor: SystemMouseCursors.text,
                                                        child: Listener(
                                                          behavior: HitTestBehavior.opaque,
                                                          onPointerDown: (event) {
                                                            _previewFocusNode.requestFocus();
                                                            _dragStartPos = event.localPosition;
                                                            _selectedPageIndex = index;
                                                            final pos = event.localPosition;

                                                            int? hitIndex;
                                                            for (int i = 0; i < words.length; i++) {
                                                              final w = words[i];
                                                              final wx = (w['x'] as num).toDouble() * scaleX;
                                                              final wy = (w['y'] as num).toDouble() * scaleY;
                                                              final ww = (w['w'] as num).toDouble() * scaleX;
                                                              final wh = (w['h'] as num).toDouble() * scaleY;
                                                              final rect = Rect.fromLTWH(wx - 2, wy - 2, ww + 4, wh + 4);
                                                              if (rect.contains(pos)) {
                                                                hitIndex = i;
                                                                break;
                                                              }
                                                            }

                                                            if (hitIndex != null) {
                                                              _selectedWordsNotifier.value = {hitIndex};
                                                            } else {
                                                              if (_selectedWordsNotifier.value.isNotEmpty) {
                                                                _selectedWordsNotifier.value = {};
                                                              }
                                                            }
                                                          },
                                                          onPointerMove: (event) {
                                                            if (_dragStartPos == null || _selectedPageIndex != index) return;
                                                            final currentPos = event.localPosition;
                                                            final dist = (currentPos - _dragStartPos!).distance;
                                                            if (dist > 3) {
                                                              final dragRect = Rect.fromPoints(_dragStartPos!, currentPos);
                                                              final newSelected = <int>{};

                                                              for (int i = 0; i < words.length; i++) {
                                                                final w = words[i];
                                                                final wx = (w['x'] as num).toDouble() * scaleX;
                                                                final wy = (w['y'] as num).toDouble() * scaleY;
                                                                final ww = (w['w'] as num).toDouble() * scaleX;
                                                                final wh = (w['h'] as num).toDouble() * scaleY;
                                                                final rect = Rect.fromLTWH(wx - 1, wy - 1, ww + 2, wh + 2);
                                                                if (dragRect.overlaps(rect)) {
                                                                  newSelected.add(i);
                                                                }
                                                              }

                                                              if (!setEquals(newSelected, _selectedWordsNotifier.value)) {
                                                                _selectedWordsNotifier.value = newSelected;
                                                              }
                                                            }
                                                          },
                                                          onPointerUp: (event) {
                                                            _dragStartPos = null;
                                                          },
                                                          child: ValueListenableBuilder<Set<int>>(
                                                            valueListenable: _selectedWordsNotifier,
                                                            builder: (context, selected, _) {
                                                              if (_selectedPageIndex != index || selected.isEmpty) {
                                                                return const SizedBox.shrink();
                                                              }
                                                              return Stack(
                                                                children: _buildContinuousLineHighlights(scaleX, scaleY, words, selected),
                                                              );
                                                            },
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                              ],
                                            )
                                          : isPageLoading
                                              ? Center(
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      const SizedBox(
                                                        width: 26,
                                                        height: 26,
                                                        child: CircularProgressIndicator(strokeWidth: 2),
                                                      ),
                                                      const SizedBox(height: 10),
                                                      Text(
                                                        'Loading Page ${index + 1}...',
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : Center(
                                                  child: Column(
                                                    mainAxisAlignment: MainAxisAlignment.center,
                                                    children: [
                                                      Icon(LucideIcons.refreshCw, size: 22, color: isDark ? Colors.white38 : Colors.black38),
                                                      const SizedBox(height: 8),
                                                      TextButton(
                                                        onPressed: () => _loadPageBytes(index),
                                                        child: Text('Retry Page ${index + 1}'),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<Set<int>>(
                valueListenable: _selectedWordsNotifier,
                builder: (context, selected, _) {
                  if (selected.isEmpty) return const SizedBox.shrink();
                  return Positioned(
                    bottom: 12,
                    right: 16,
                    child: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(20),
                      color: const Color(0xFF2563EB),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _copySelectedText,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.copy, size: 12, color: Colors.white),
                              const SizedBox(width: 6),
                              Text(
                                '${selected.length} words · Click / Ctrl+C to Copy',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (_currentDoc.isPdf)
                Positioned(
                  bottom: 12,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (isDark ? const Color(0xFF0F172A) : Colors.white).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                      border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_pageCount > 1) ...[
                          InkWell(
                            onTap: _currentPage > 0 ? () => _scrollToPage(_currentPage - 1) : null,
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                LucideIcons.chevronLeft,
                                size: 14,
                                color: _currentPage > 0 ? (isDark ? Colors.white70 : Colors.black87) : Colors.grey.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(LucideIcons.fileText, size: 12, color: Color(0xFFEF4444)),
                        const SizedBox(width: 6),
                        Text(
                          _pageCount > 1
                              ? 'Page ${_currentPage + 1} of $_pageCount · Scroll to view all'
                              : 'PDF Preview',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        if (_pageCount > 1) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: _currentPage < _pageCount - 1 ? () => _scrollToPage(_currentPage + 1) : null,
                            borderRadius: BorderRadius.circular(10),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                LucideIcons.chevronRight,
                                size: 14,
                                color: _currentPage < _pageCount - 1 ? (isDark ? Colors.white70 : Colors.black87) : Colors.grey.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPdfFallback(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(24),
      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(LucideIcons.fileText, size: 40, color: Color(0xFFEF4444)),
            ),
            const SizedBox(height: 16),
            Text(
              _currentDoc.originalFilename,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'PDF Document · ${_currentDoc.formattedFileSize}',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() => _showOcr = true);
                  },
                  icon: const Icon(LucideIcons.scanText, size: 14),
                  label: const Text('View OCR Text'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () => _downloadAndSaveDoc(context, _currentDoc),
                  icon: const Icon(LucideIcons.download, size: 14),
                  label: const Text('Download PDF'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final doc = _currentDoc;
    final extracted = _currentExtracted;
    final fields = doc.fieldsSchema;
    final hasUnsaved = _hasUnsavedChanges;

    return PopScope(
      canPop: !hasUnsaved,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context, rootNavigator: true);
        final canClose = await _handleCloseAttempt();
        if (canClose && mounted) {
          navigator.pop();
        }
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            if (hasUnsaved && !_isSaving) {
              _saveChanges();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyC, control: true): () {
            if (_selectedWordsNotifier.value.isNotEmpty) {
              _copySelectedText();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () {
            if (_selectedWordsNotifier.value.isNotEmpty) {
              _copySelectedText();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Dialog(
            backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            insetPadding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100, maxHeight: 780),
              child: Column(children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
                  child: Row(children: [
                    Icon(doc.isPdf ? LucideIcons.fileText : LucideIcons.image,
                      color: doc.isPdf ? const Color(0xFFEF4444) : AppColors.primary, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(
                          child: Text(doc.title,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15,
                              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                            overflow: TextOverflow.ellipsis),
                        ),
                        const SizedBox(width: 8),
                        _StatusBadge(doc.status),
                        if (hasUnsaved) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.pencil, size: 10, color: Color(0xFFF59E0B)),
                                const SizedBox(width: 4),
                                Text(
                                  '$_unsavedCount Unsaved',
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ]),
                      const SizedBox(height: 2),
                      Text('${doc.docUniqueId} · ${doc.documentTypeName} · ${doc.formattedFileSize}',
                        style: TextStyle(fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                    ])),

                    // 1. Prominent SAVE BUTTON (Left of Reprocess)
                    FilledButton.icon(
                      onPressed: hasUnsaved && !_isSaving ? () => _saveChanges() : null,
                      icon: _isSaving
                          ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white))
                          : const Icon(LucideIcons.save, size: 13),
                      label: Text(
                        _isSaving
                            ? 'Saving...'
                            : hasUnsaved
                                ? 'Save Changes ($_unsavedCount)'
                                : 'Save',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: hasUnsaved ? const Color(0xFF10B981) : (isDark ? Colors.white12 : Colors.black12),
                        foregroundColor: hasUnsaved ? Colors.white : (isDark ? Colors.white38 : Colors.black38),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Close (X) button with dirty guard
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 16),
                      tooltip: 'Close modal',
                      onPressed: () async {
                        final navigator = Navigator.of(context, rootNavigator: true);
                        final canClose = await _handleCloseAttempt();
                        if (canClose && mounted) {
                          navigator.pop();
                        }
                      },
                    ),
                  ]),
                ),
                const Divider(height: 1),

                // Two-column body
                Expanded(child: Row(children: [
                  // Left column: Document / OCR Preview
                  Expanded(flex: 5, child: Container(
                    color: isDark ? const Color(0xFF0B0F19) : const Color(0xFFF8FAFC),
                    child: Column(children: [
                      // Toolbar
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                        child: Row(children: [
                          Text(_showOcr ? 'OCR' : 'Preview',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          if (!_showOcr && _pageCount > 1) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  InkWell(
                                    onTap: _currentPage > 0 ? () => _scrollToPage(_currentPage - 1) : null,
                                    borderRadius: BorderRadius.circular(10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        LucideIcons.chevronLeft,
                                        size: 13,
                                        color: _currentPage > 0
                                            ? (isDark ? Colors.white70 : Colors.black87)
                                            : Colors.grey.withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 3),
                                    child: Text(
                                      '${_currentPage + 1} / $_pageCount',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isDark ? Colors.white : Colors.black87,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: _currentPage < _pageCount - 1 ? () => _scrollToPage(_currentPage + 1) : null,
                                    borderRadius: BorderRadius.circular(10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(2),
                                      child: Icon(
                                        LucideIcons.chevronRight,
                                        size: 13,
                                        color: _currentPage < _pageCount - 1
                                            ? (isDark ? Colors.white70 : Colors.black87)
                                            : Colors.grey.withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (!_showOcr) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${(_zoom * 100).round()}%',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: const Icon(LucideIcons.zoomIn, size: 14),
                            tooltip: 'Zoom In (+)',
                            onPressed: _zoomIn,
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: const Icon(LucideIcons.zoomOut, size: 14),
                            tooltip: 'Zoom Out (-)',
                            onPressed: _zoomOut,
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: const Icon(LucideIcons.maximize2, size: 14),
                            tooltip: 'Fit / Reset 100%',
                            onPressed: _resetZoom,
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: Icon(
                              _enableSelectableOverlay ? LucideIcons.mousePointerClick : LucideIcons.mousePointer,
                              size: 14,
                              color: _enableSelectableOverlay ? AppColors.primary : null,
                            ),
                            tooltip: _enableSelectableOverlay
                                ? 'Lens Text Copy: ON (Click/Drag to Copy Text)'
                                : 'Lens Text Copy: OFF',
                            onPressed: () {
                              setState(() => _enableSelectableOverlay = !_enableSelectableOverlay);
                            },
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: Icon(_showOcr ? LucideIcons.image : LucideIcons.scanText, size: 14),
                            tooltip: _showOcr ? 'Show Preview' : 'Show OCR Text',
                            onPressed: () => setState(() => _showOcr = !_showOcr),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            icon: const Icon(LucideIcons.download, size: 14),
                            tooltip: 'Download File',
                            onPressed: () => _downloadAndSaveDoc(context, doc),
                          ),
                        ]),
                      ),
                      // Content
                      Expanded(child: Center(
                        child: _showOcr
                            ? Column(children: [
                                if (_highlightedSource != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    color: AppColors.primary.withValues(alpha: 0.12),
                                    child: Row(children: [
                                      const Icon(LucideIcons.fileSearch, size: 12, color: AppColors.primary),
                                      const SizedBox(width: 6),
                                      Expanded(child: Text('Source for: "$_highlightedSource"',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                                      GestureDetector(
                                        onTap: () => setState(() => _highlightedSource = null),
                                        child: const Icon(LucideIcons.x, size: 12, color: AppColors.primary),
                                      ),
                                    ]),
                                  ),
                                Expanded(
                                  child: Builder(
                                    builder: (context) {
                                      final ocrText = _getFormattedOcrText();
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                            decoration: BoxDecoration(
                                              color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.04),
                                              border: Border(
                                                bottom: BorderSide(
                                                  color: isDark ? Colors.white10 : Colors.black12,
                                                ),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(LucideIcons.fileText, size: 13, color: AppColors.primary),
                                                const SizedBox(width: 8),
                                                Text(
                                                  _ocrWords.isNotEmpty
                                                      ? '${_ocrWords.length} Words Extracted · Formatted Layout'
                                                      : 'Raw OCR Content',
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                                ),
                                                const Spacer(),
                                                FilledButton.icon(
                                                  onPressed: ocrText.isNotEmpty && ocrText != '(No OCR text extracted)'
                                                      ? () {
                                                          Clipboard.setData(ClipboardData(text: ocrText));
                                                          _showCopyToast('Full Document Text');
                                                        }
                                                      : null,
                                                  icon: const Icon(LucideIcons.copy, size: 12),
                                                  label: const Text('Copy Full Text', style: TextStyle(fontSize: 11)),
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor: AppColors.primary,
                                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                                    visualDensity: VisualDensity.compact,
                                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Expanded(
                                            child: SingleChildScrollView(
                                              padding: const EdgeInsets.all(18),
                                              child: SelectableText(
                                                ocrText,
                                                style: TextStyle(
                                                  fontSize: (11.5 * _zoom).clamp(9.0, 24.0),
                                                  height: 1.55,
                                                  fontFamily: 'Consolas, monospace',
                                                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ])
                            : _buildDocumentPreview(isDark),
                      )),
                    ]),
                  )),
                  const VerticalDivider(width: 1),

                  // Right column: Dynamic Extracted Information (Editable)
                  Expanded(flex: 6, child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        const Icon(LucideIcons.sparkles, size: 14, color: AppColors.primary),
                        const SizedBox(width: 6),
                        const Text('Extracted Information',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primary)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: (doc.aiProvider.contains('Gemini') ? AppColors.primary : const Color(0xFF10B981)).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (doc.aiProvider.contains('Gemini') ? AppColors.primary : const Color(0xFF10B981)).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                doc.aiProvider.contains('Gemini') ? LucideIcons.sparkles : LucideIcons.zap,
                                size: 10,
                                color: doc.aiProvider.contains('Gemini') ? AppColors.primary : const Color(0xFF10B981),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                doc.aiProvider,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: doc.aiProvider.contains('Gemini') ? AppColors.primary : const Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${extracted.length} fields', style: TextStyle(fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
                      ]),
                      const SizedBox(height: 12),

                      if (extracted.isEmpty && fields.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(child: Text('No structured data extracted.')),
                        )
                      else ...[
                        // Render schema fields first
                        if (fields.isNotEmpty) ...[
                          for (final f in fields) ...[
                            _ExtractedRow(
                              keyName: f.fieldKey,
                              label: f.fieldLabel,
                              type: f.typeLabel,
                              value: '${extracted[f.fieldKey] ?? 'Not found'}',
                              originalValue: '${_initialExtracted[f.fieldKey] ?? 'Not found'}',
                              confidence: doc.confidenceFor(f.fieldKey),
                              isDark: isDark,
                              isEditing: _editingFieldKey == f.fieldKey,
                              isManuallyEdited: _manuallyEditedKeys.contains(f.fieldKey) ||
                                  (_currentExtracted[f.fieldKey] != _initialExtracted[f.fieldKey]),
                              editController: _inlineEditCtrl,
                              onStartEdit: () => _startEditingField(f.fieldKey, '${extracted[f.fieldKey] ?? ''}'),
                              onSaveEdit: () => _applyInlineEdit(f.fieldKey),
                              onCancelEdit: _cancelInlineEdit,
                              onRevert: () => _revertField(f.fieldKey),
                              onViewSource: () {
                                setState(() {
                                  _showOcr = true;
                                  _highlightedSource = '${extracted[f.fieldKey]}';
                                });
                              },
                            ),
                          ],
                          // Extra custom fields added by user not in schema (exclude internal system keys starting with _)
                          for (final e in extracted.entries) ...[
                            if (!e.key.startsWith('_') && e.key != 'description' && e.key != 'notes' && !fields.any((f) => f.fieldKey == e.key))
                              _ExtractedRow(
                                keyName: e.key,
                                label: _getFieldLabel(e.key),
                                type: 'Custom',
                                value: '${e.value}',
                                originalValue: '${_initialExtracted[e.key] ?? 'Not found'}',
                                confidence: doc.confidenceFor(e.key),
                                isDark: isDark,
                                isEditing: _editingFieldKey == e.key,
                                isManuallyEdited: _manuallyEditedKeys.contains(e.key) ||
                                    (_currentExtracted[e.key] != _initialExtracted[e.key]),
                                editController: _inlineEditCtrl,
                                onStartEdit: () => _startEditingField(e.key, '${e.value}'),
                                onSaveEdit: () => _applyInlineEdit(e.key),
                                onCancelEdit: _cancelInlineEdit,
                                onRevert: () => _revertField(e.key),
                                onViewSource: () {
                                  setState(() {
                                    _showOcr = true;
                                    _highlightedSource = '${e.value}';
                                  });
                                },
                              ),
                          ],
                        ] else ...[
                          for (final e in extracted.entries) ...[
                            if (!e.key.startsWith('_') && e.key != 'description' && e.key != 'notes')
                              _ExtractedRow(
                                keyName: e.key,
                                label: _getFieldLabel(e.key),
                                type: 'Text',
                                value: '${e.value}',
                                originalValue: '${_initialExtracted[e.key] ?? 'Not found'}',
                                confidence: doc.confidenceFor(e.key),
                                isDark: isDark,
                                isEditing: _editingFieldKey == e.key,
                                isManuallyEdited: _manuallyEditedKeys.contains(e.key) ||
                                    (_currentExtracted[e.key] != _initialExtracted[e.key]),
                                editController: _inlineEditCtrl,
                                onStartEdit: () => _startEditingField(e.key, '${e.value}'),
                                onSaveEdit: () => _applyInlineEdit(e.key),
                                onCancelEdit: _cancelInlineEdit,
                                onRevert: () => _revertField(e.key),
                                onViewSource: () {
                                  setState(() {
                                    _showOcr = true;
                                    _highlightedSource = '${e.value}';
                                  });
                                },
                              ),
                          ],
                        ],

                        const SizedBox(height: 14),

                        // Fixed-height scrollable Description / Remarks Field
                        Container(
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                            ),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(LucideIcons.fileText, size: 13, color: AppColors.primary),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Description / Remarks (विवरण)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                    ),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Scrollable',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 110,
                                child: Scrollbar(
                                  controller: _descScrollCtrl,
                                  thumbVisibility: true,
                                  child: TextField(
                                    controller: _descCtrl,
                                    scrollController: _descScrollCtrl,
                                    maxLines: null,
                                    expands: true,
                                    textAlignVertical: TextAlignVertical.top,
                                    keyboardType: TextInputType.multiline,
                                    onChanged: (val) {
                                      setState(() {
                                        _currentExtracted['description'] = val;
                                      });
                                    },
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Type or paste document description, inspection remarks, or notes here...',
                                      hintStyle: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? Colors.white38 : Colors.black38,
                                      ),
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      errorBorder: InputBorder.none,
                                      focusedErrorBorder: InputBorder.none,
                                      disabledBorder: InputBorder.none,
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ]),
                  )),
                ])),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExtractedRow extends StatelessWidget {
  final String keyName;
  final String label;
  final String type;
  final String value;
  final String originalValue;
  final double? confidence;
  final bool isDark;
  final bool isEditing;
  final bool isManuallyEdited;
  final TextEditingController editController;
  final VoidCallback onStartEdit;
  final VoidCallback onSaveEdit;
  final VoidCallback onCancelEdit;
  final VoidCallback onRevert;
  final VoidCallback onViewSource;

  const _ExtractedRow({
    required this.keyName,
    required this.label,
    required this.type,
    required this.value,
    required this.originalValue,
    this.confidence,
    required this.isDark,
    required this.isEditing,
    required this.isManuallyEdited,
    required this.editController,
    required this.onStartEdit,
    required this.onSaveEdit,
    required this.onCancelEdit,
    required this.onRevert,
    required this.onViewSource,
  });

  @override
  Widget build(BuildContext context) {
    final isNotFound = value == 'Not found';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isEditing
            ? AppColors.primary.withValues(alpha: 0.08)
            : (isManuallyEdited
                ? const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.12 : 0.06)
                : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC))),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isEditing
              ? AppColors.primary
              : (isManuallyEdited
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.4)
                  : (isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE2E8F0))),
        ),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        // 1. Label & Type
        Expanded(
          flex: 3,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.primary),
                  overflow: TextOverflow.ellipsis),
              ),
              if (isManuallyEdited) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text('Edited', style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B))),
                ),
              ],
            ]),
            Text(type, style: TextStyle(fontSize: 9, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          ]),
        ),

        // 2. Value OR Inline Input Box
        Expanded(
          flex: 5,
          child: isEditing
              ? Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 32,
                        child: TextField(
                          controller: editController,
                          autofocus: true,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Enter value...',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(6),
                              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                            ),
                          ),
                          inputFormatters: [LegacyHindiTextInputFormatter()],
                          onChanged: (val) {
                            if (LegacyHindiDecoder.isLegacyHindi(val)) {
                              final dec = LegacyHindiDecoder.decode(val);
                              editController.value = TextEditingValue(
                                text: dec,
                                selection: TextSelection.collapsed(offset: dec.length),
                              );
                            }
                          },
                          onSubmitted: (_) => onSaveEdit(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(LucideIcons.clipboardPaste, size: 14, color: AppColors.primary),
                      tooltip: 'Paste from clipboard',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data != null && data.text != null && data.text!.isNotEmpty) {
                          editController.text = LegacyHindiDecoder.decode(data.text!);
                        }
                      },
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.check, size: 15, color: Color(0xFF10B981)),
                      tooltip: 'Confirm change',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                      onPressed: onSaveEdit,
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 15, color: Color(0xFFEF4444)),
                      tooltip: 'Cancel',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                      onPressed: onCancelEdit,
                    ),
                  ],
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isNotFound
                          ? (isDark ? Colors.white38 : Colors.black38)
                          : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                    ),
                  ),
                  if (!isManuallyEdited && confidence != null && confidence! > 0) ...[
                    const SizedBox(height: 3),
                    _ConfidenceBadge(confidence!),
                  ],
                ]),
        ),

        // 3. Action icons in suffix: Edit pencil, Revert, View Source
        if (!isEditing) ...[
          // Suffix Edit Icon (Pencil)
          IconButton(
            icon: const Icon(LucideIcons.pencil, size: 13, color: AppColors.primary),
            tooltip: 'Edit this field',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: onStartEdit,
          ),

          // Revert Button if manually changed
          if (isManuallyEdited)
            IconButton(
              icon: const Icon(LucideIcons.undo2, size: 13, color: Color(0xFFF59E0B)),
              tooltip: 'Revert to auto-extracted: "$originalValue"',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: onRevert,
            ),

          // Source View button
          if (!isNotFound)
            InkWell(
              onTap: onViewSource,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.fileSearch, size: 11, color: AppColors.primary),
                  const SizedBox(width: 2),
                  const Text('Source', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.primary)),
                ]),
              ),
            ),
        ],
      ]),
    );
  }
}

// ─── Edit Extracted Data Modal ─────────────────────────────────────────────

class _EditDataModal extends ConsumerStatefulWidget {
  final ProjectDocumentModel doc;
  const _EditDataModal({required this.doc});

  @override
  ConsumerState<_EditDataModal> createState() => _EditDataModalState();
}

class _EditDataModalState extends ConsumerState<_EditDataModal> {
  final Map<String, TextEditingController> _ctrls = {};
  late TextEditingController _titleCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.doc.title);
    for (final e in widget.doc.extractedData.entries) {
      _ctrls[e.key] = TextEditingController(text: '${e.value}');
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final c in _ctrls.values) { c.dispose(); }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final data = {for (final e in _ctrls.entries) e.key: e.value.text.trim()};
    final newStatus = _evaluateDocStatus(widget.doc.fieldsSchema, data);
    final updated = await ref.read(documentListProvider.notifier).updateExtractedData(
      docId: widget.doc.id,
      title: _titleCtrl.text.trim(),
      extractedData: data,
      status: newStatus,
    );
    if (mounted) {
      setState(() => _saving = false);
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      final ok = updated != null;
      final isComplete = newStatus == 'Completed';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? (isComplete ? 'Changes saved! All fields complete — marked Completed.' : 'Changes saved! Some fields missing — marked Needs Review.')
            : 'Failed to save.'),
        backgroundColor: ok ? (isComplete ? AppColors.success : AppColors.warning) : AppColors.error,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fields = widget.doc.fieldsSchema;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final inputBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final labelColor = isDark ? Colors.white54 : const Color(0xFF64748B);
    final textColor = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final borderNormal = BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0));
    const focusedBorder = BorderSide(color: AppColors.primary, width: 1.5);

    InputDecoration inputDeco(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1), fontSize: 13),
      filled: true,
      fillColor: inputBg,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: borderNormal),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: borderNormal),
      focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10)), borderSide: focusedBorder),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    );

    final allEntries = fields.isNotEmpty
        ? fields.where((f) => _ctrls.containsKey(f.fieldKey)).toList()
        : <ExtractionFieldModel>[];
    final extraEntries = fields.isEmpty
        ? _ctrls.entries.where((e) => !e.key.startsWith('_')).toList()
        : <MapEntry<String, TextEditingController>>[];

    return Dialog(
      backgroundColor: cardBg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Header ────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0))),
            ),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(LucideIcons.edit2, color: AppColors.primary, size: 16),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Edit Extracted Data', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: textColor)),
                Text(widget.doc.docUniqueId, style: TextStyle(fontSize: 11, color: labelColor)),
              ])),
              IconButton(
                icon: Icon(LucideIcons.x, size: 16, color: labelColor),
                onPressed: () { if (Navigator.of(context, rootNavigator: true).canPop()) Navigator.of(context, rootNavigator: true).pop(); },
              ),
            ]),
          ),

          // ── Body ────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Document Title', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: labelColor, letterSpacing: 0.3)),
                const SizedBox(height: 6),
                TextField(
                  controller: _titleCtrl,
                  style: TextStyle(fontSize: 13, color: textColor, fontWeight: FontWeight.w600),
                  decoration: inputDeco('Document title'),
                ),
                if (allEntries.isNotEmpty || extraEntries.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Row(children: [
                    Container(width: 3, height: 16, decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 8),
                    Text('Extracted Fields', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: textColor)),
                  ]),
                  const SizedBox(height: 12),
                  _buildFieldGrid(allEntries.isNotEmpty
                    ? allEntries.map((f) => _FieldPair(f.fieldLabel, _ctrls[f.fieldKey]!, f.typeLabel)).toList()
                    : extraEntries.map((e) => _FieldPair(e.key, e.value, '')).toList(),
                    textColor, labelColor, inputDeco),
                ],
              ]),
            ),
          ),

          // ── Footer ────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0))),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              OutlinedButton(
                onPressed: _saving ? null : () { if (Navigator.of(context, rootNavigator: true).canPop()) Navigator.of(context, rootNavigator: true).pop(); },
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                ),
                icon: _saving
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(LucideIcons.save, size: 14),
                label: Text(_saving ? 'Saving...' : 'Save Changes'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildFieldGrid(List<_FieldPair> pairs, Color textColor, Color labelColor, InputDecoration Function(String) inputDeco) {
    final rows = <Widget>[];
    for (var i = 0; i < pairs.length; i += 2) {
      final left = pairs[i];
      final right = (i + 1 < pairs.length) ? pairs[i + 1] : null;
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: _singleField(left, textColor, labelColor, inputDeco)),
        if (right != null) ...[const SizedBox(width: 14), Expanded(child: _singleField(right, textColor, labelColor, inputDeco))]
        else const Expanded(child: SizedBox()),
      ]));
      rows.add(const SizedBox(height: 14));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget _singleField(_FieldPair pair, Color textColor, Color labelColor, InputDecoration Function(String) inputDeco) {
    final isEmpty = pair.ctrl.text.trim().isEmpty || pair.ctrl.text.trim().toLowerCase() == 'not found';
    final emptyBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 1.2),
    );
    final deco = isEmpty
        ? inputDeco(pair.hint).copyWith(
            filled: true,
            fillColor: const Color(0xFFFFFBEB),
            border: emptyBorder,
            enabledBorder: emptyBorder,
            suffixIcon: const Icon(Icons.warning_amber_rounded, size: 16, color: Color(0xFFF59E0B)),
          )
        : inputDeco(pair.hint);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(pair.label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: isEmpty ? const Color(0xFFF59E0B) : labelColor, letterSpacing: 0.2)),
        if (isEmpty) ...[
          const SizedBox(width: 4),
          const Text('Required', style: TextStyle(fontSize: 9, color: Color(0xFFF59E0B), fontWeight: FontWeight.w600)),
        ],
      ]),
      const SizedBox(height: 5),
      TextField(controller: pair.ctrl, style: TextStyle(fontSize: 13, color: textColor), decoration: deco),
    ]);
  }
}

class _FieldPair {
  final String label;
  final TextEditingController ctrl;
  final String hint;
  const _FieldPair(this.label, this.ctrl, this.hint);
}

// ═══════════════════════════════════════════════════════════════
// TAB 3 — DOCUMENT SETTINGS (Simplified & Clean)
// ═══════════════════════════════════════════════════════════════

class _DocumentSettingsTab extends ConsumerStatefulWidget {
  const _DocumentSettingsTab();

  @override
  ConsumerState<_DocumentSettingsTab> createState() => _DocumentSettingsTabState();
}

class _DocumentSettingsTabState extends ConsumerState<_DocumentSettingsTab> {
  int? _openTypeId;
  bool _isRefreshing = false;

  Future<void> _refreshTypes() async {
    setState(() => _isRefreshing = true);
    await ref.read(documentTypesProvider.notifier).loadTypes();
    if (mounted) {
      setState(() => _isRefreshing = false);
    }
  }

  void _showAiSettings() {
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => const _AiSettingsModal(),
    );
  }

  void _showCreateType() {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool isSaving = false;

    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(LucideIcons.filePlus2, color: AppColors.primary, size: 18),
            SizedBox(width: 8),
            Text('New Document Type', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
          content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Document Type Name *', hintText: 'e.g. Hospital Report'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description', hintText: 'e.g. Medical laboratory and hospital reports'),
            ),
          ])),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () {
                Navigator.of(ctx, rootNavigator: true).pop();
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: isSaving ? null : () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                setDialogState(() => isSaving = true);
                // ✅ Pehle API call karo, phir dialog close karo
                final created = await ref.read(documentTypesProvider.notifier).addType(
                  name: name, description: descCtrl.text.trim(),
                );
                if (ctx.mounted) {
                  Navigator.of(ctx, rootNavigator: true).pop();
                }
                if (created != null && mounted) {
                  setState(() => _openTypeId = created.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Document type "$name" created successfully!'),
                      backgroundColor: const Color(0xFF10B981),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } else if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to create document type "$name". Please check if engine is running.'),
                      backgroundColor: const Color(0xFFEF4444),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              child: isSaving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteType(DocumentTypeModel t) => showDialog(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: const Text('Delete Document Type?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      content: Text('Delete "${t.name}"? This cannot be undone. Associated documents will lose their type reference.'),
      actions: [
        TextButton(
          onPressed: () {
            if (Navigator.of(ctx, rootNavigator: true).canPop()) {
              Navigator.of(ctx, rootNavigator: true).pop();
            }
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          onPressed: () async {
            if (Navigator.of(ctx, rootNavigator: true).canPop()) {
              Navigator.of(ctx, rootNavigator: true).pop();
            }
            await ref.read(documentTypesProvider.notifier).deleteType(t.id);
            if (mounted && _openTypeId == t.id) setState(() => _openTypeId = null);
          },
          child: const Text('Delete'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final typesAsync = ref.watch(documentTypesProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Header
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Document Settings', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
                color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
              Text('Document Types & Fields · Configure dynamic fields for automated extraction.',
                style: TextStyle(fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
            ])),
            // Refresh Button
            Tooltip(
              message: 'Refresh Document Settings',
              child: InkWell(
                onTap: _isRefreshing ? null : _refreshTypes,
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.75),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.16)
                          : const Color(0xFFCBD5E1),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: _isRefreshing
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isDark ? Colors.white : AppColors.primary,
                            ),
                          ),
                        )
                      : Icon(
                          LucideIcons.refreshCw,
                          size: 14,
                          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // OCR Engine Setup Button
            InkWell(
              onTap: _showAiSettings,
              borderRadius: BorderRadius.circular(30),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    width: 1.2,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(LucideIcons.sparkles, size: 13, color: AppColors.primary),
                    SizedBox(width: 6),
                    Text(
                      'OCR Engine Setup',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),

            InkWell(
              onTap: _showCreateType,
              borderRadius: BorderRadius.circular(30),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.16)
                        : const Color(0xFFCBD5E1),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : AppColors.primary.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.plus,
                        size: 13,
                        color: isDark ? Colors.white : AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'New Document Type',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
          const SizedBox(height: 18),

          typesAsync.when(
            data: (types) {
              if (types.isEmpty) return _EmptySettingsState(onAdd: _showCreateType, isDark: isDark);

              if (_openTypeId == null && types.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _openTypeId == null) setState(() => _openTypeId = types.first.id);
                });
              }

              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Left: types cards
                SizedBox(width: 270, child: Column(children: types.map((t) => _TypeCard(
                  t: t, isSelected: _openTypeId == t.id, isDark: isDark,
                  onManage: () => setState(() => _openTypeId = t.id),
                  onDelete: () => _deleteType(t),
                )).toList())),
                const SizedBox(width: 18),

                // Right: schema builder
                Expanded(child: _openTypeId == null
                  ? Container(
                      height: 280,
                      decoration: _cardDecor(isDark),
                      child: Center(child: Text('Select a document type to manage fields',
                        style: TextStyle(color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight))))
                  : _SchemaBuilder(typeId: _openTypeId!, types: types, isDark: isDark)),
              ]);
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error: $e'),
          ),
        ]),
      )),
    );
  }
}

class _TypeCard extends StatelessWidget {
  final DocumentTypeModel t;
  final bool isSelected, isDark;
  final VoidCallback onManage, onDelete;
  const _TypeCard({required this.t, required this.isSelected, required this.isDark, required this.onManage, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.04)
            : (isDark ? AppColors.surfaceDark : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected
              ? AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38)
              : (isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0)),
          width: 1.0,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(t.name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13,
            color: isSelected ? AppColors.primary : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)))),
          GestureDetector(onTap: onDelete,
            child: Icon(LucideIcons.trash2, size: 13, color: isDark ? Colors.white30 : Colors.black26)),
        ]),
        if (t.description?.isNotEmpty == true) ...[
          const SizedBox(height: 3),
          Text(t.description!, style: TextStyle(fontSize: 11,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 8),
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text('${t.fieldsCount} Fields • ${t.searchableFieldsCount} Searchable',
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppColors.primary)),
          ),
          const Spacer(),
          TextButton(
            onPressed: onManage,
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            child: const Text('Manage Fields', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
        ]),
      ]),
    );
  }
}

class _SchemaBuilder extends ConsumerStatefulWidget {
  final int typeId;
  final List<DocumentTypeModel> types;
  final bool isDark;
  const _SchemaBuilder({required this.typeId, required this.types, required this.isDark});

  @override
  ConsumerState<_SchemaBuilder> createState() => _SchemaBuilderState();
}

class _SchemaBuilderState extends ConsumerState<_SchemaBuilder> {
  final _keyCtrl = TextEditingController();
  final _labelCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();
  String _fieldType = 'text';
  bool _required = false;
  bool _searchable = true;
  bool _adding = false;
  String? _keyError; // Shown when a non-ASCII label is entered but key is left blank
  bool _hindiMode = false; // Toggle for Hinglish -> Hindi typing

  static const List<({String label, String key, String type, String hint})> _presets = kDocumentFieldPresets;

  void _applyPreset(({String label, String key, String type, String hint}) p) {
    setState(() {
      _labelCtrl.text = p.label;
      _keyCtrl.text = p.key;
      _fieldType = p.type;
      _hintCtrl.text = p.hint;
      _keyError = null;
    });
  }

  static const _types = [
    ('text', 'Text'), ('alphanumeric', 'Alphanumeric (Code / ID)'), ('number', 'Number'), ('date', 'Date'),
    ('time', 'Time'), ('datetime', 'Date & Time'), ('decimal', 'Decimal'),
    ('boolean', 'Boolean'), ('select', 'Select'), ('currency', 'Currency'),
  ];

  @override
  void dispose() {
    _keyCtrl.dispose(); _labelCtrl.dispose(); _hintCtrl.dispose();
    super.dispose();
  }

  /// Returns true if [s] contains any character outside the printable ASCII range.
  /// Used to detect Hindi / Unicode labels and skip ASCII-only key auto-generation.
  bool _hasNonAscii(String s) => s.runes.any((r) => r > 127);

  Future<void> _add() async {
    final label = _labelCtrl.text.trim();
    String key = _keyCtrl.text.trim().toLowerCase().replaceAll(' ', '_');

    // Auto-generate key from label if key is empty
    if (key.isEmpty && label.isNotEmpty) {
      if (!_hasNonAscii(label)) {
        key = label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').trim();
      } else {
        key = HindiTransliteration.suggestFieldKey(label);
      }
    } else if (_hasNonAscii(key)) {
      key = HindiTransliteration.suggestFieldKey(key);
    }

    // Clean key
    key = key.replaceAll(RegExp(r'[^a-z0-9_]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

    // Label must not be empty
    if (label.isEmpty) return;

    // Fallback key if still empty
    if (key.isEmpty) {
      key = 'field_${DateTime.now().millisecondsSinceEpoch % 100000}';
    }

    setState(() { _adding = true; _keyError = null; });
    await ref.read(extractionFieldsFamily(widget.typeId).notifier).addField(
      fieldKey: key, fieldLabel: label, fieldType: _fieldType,
      descriptionHint: _hintCtrl.text.trim(),
      isRequired: _required, isSearchable: _searchable,
    );
    await ref.read(documentTypesProvider.notifier).loadTypes();
    setState(() {
      _adding = false; _keyCtrl.clear(); _labelCtrl.clear(); _hintCtrl.clear();
      _keyError = null; _required = false; _searchable = true; _fieldType = 'text';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final fieldsAsync = ref.watch(extractionFieldsFamily(widget.typeId));
    final t = widget.types.firstWhere((x) => x.id == widget.typeId, orElse: () => widget.types.first);
    final fill = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)));

    return Container(
      decoration: _cardDecor(isDark),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t.name} — Fields', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
            Text('System will extract ONLY these configured fields when a document of this type is uploaded.',
              style: TextStyle(fontSize: 11, color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          ])),
        ]),
        const SizedBox(height: 14),

        // Add field inline panel
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('+ Add Field', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppColors.primary)),
                // Hindi typing mode toggle pill
                InkWell(
                  onTap: () => setState(() => _hindiMode = !_hindiMode),
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: _hindiMode
                          ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.12)
                          : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04)),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _hindiMode ? AppColors.primary : (isDark ? Colors.white24 : Colors.black12),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _hindiMode ? LucideIcons.languages : LucideIcons.type,
                          size: 13,
                          color: _hindiMode ? AppColors.primary : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _hindiMode ? 'A ➔ अ (Hindi Mode ON)' : 'A ➔ अ (Hinglish Mode)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: _hindiMode ? FontWeight.bold : FontWeight.normal,
                            color: _hindiMode ? AppColors.primary : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Quick Preset Chips for 1-click field configuration
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    'Quick Presets: ',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                  ..._presets.map((p) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => _applyPreset(p),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark ? Colors.white12 : const Color(0xFFBFDBFE),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.plus, size: 10, color: AppColors.primary),
                            const SizedBox(width: 3),
                            Text(
                              p.label,
                              style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
                ],
              ),
            ),
            const SizedBox(height: 10),

            Row(children: [
              Expanded(flex: 3, child: TextField(
                controller: _labelCtrl,
                onChanged: (v) {
                  // Clear any previous key validation error when the label changes.
                  if (_keyError != null) setState(() => _keyError = null);

                  // If Hindi Mode is active and word ends with space, transliterate to Devanagari
                  if (_hindiMode && v.endsWith(' ')) {
                    final transliterated = '${HindiTransliteration.transliterateText(v.trimRight())} ';
                    if (transliterated != v) {
                      _labelCtrl.value = TextEditingValue(
                        text: transliterated,
                        selection: TextSelection.collapsed(offset: transliterated.length),
                      );
                      // Auto-suggest key
                      if (_keyCtrl.text.isEmpty || _hasNonAscii(_keyCtrl.text)) {
                        final suggestedKey = HindiTransliteration.suggestFieldKey(transliterated);
                        if (suggestedKey.isNotEmpty) {
                          _keyCtrl.text = suggestedKey;
                        }
                      }
                      return;
                    }
                  }

                  // Auto-sync the key field ONLY for pure-ASCII (English) labels.
                  if (!_hasNonAscii(v)) {
                    final generated = v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
                    if (_keyCtrl.text.isEmpty || _keyCtrl.text == generated) {
                      _keyCtrl.text = generated;
                    }
                  } else {
                    // For Hindi / Unicode labels, auto-suggest ASCII key if key is empty
                    if (_keyCtrl.text.isEmpty) {
                      final suggestedKey = HindiTransliteration.suggestFieldKey(v);
                      if (suggestedKey.isNotEmpty) {
                        _keyCtrl.text = suggestedKey;
                      }
                    }
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Field Label *',
                  hintText: _hindiMode ? 'Type "dinank " for "दिनांक"' : 'e.g. Patient Name or दिनांक',
                  suffixIcon: _hindiMode
                      ? const Tooltip(
                          message: 'Hinglish to Hindi typing active. Press space after word.',
                          child: Icon(LucideIcons.languages, size: 14, color: AppColors.primary),
                        )
                      : null,
                  filled: true, fillColor: fill, border: border, enabledBorder: border,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true, labelStyle: const TextStyle(fontSize: 11)),
                style: const TextStyle(fontSize: 12),
              )),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: TextField(
                controller: _keyCtrl,
                onChanged: (_) { if (_keyError != null) setState(() => _keyError = null); },
                decoration: InputDecoration(
                  labelText: 'Field Key', hintText: 'e.g. patient_name',
                  errorText: _keyError,
                  errorMaxLines: 2,
                  filled: true, fillColor: fill, border: border, enabledBorder: border,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true, labelStyle: const TextStyle(fontSize: 11)),
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              )),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: PopupMenuButton<String>(
                  tooltip: 'Select Data Type',
                  position: PopupMenuPosition.under,
                  offset: const Offset(0, 6),
                  shape: apexPopupMenuShape(isDark),
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  elevation: 8,
                  onSelected: (val) => setState(() => _fieldType = val),
                  itemBuilder: (ctx) => _types.map((t) {
                    final isSel = _fieldType == t.$1;
                    return PopupMenuItem<String>(
                      value: t.$1,
                      height: 38,
                      padding: EdgeInsets.zero,
                      child: ApexMenuHoverTile(
                        label: t.$2,
                        isDark: isDark,
                        isSelected: isSel,
                        trailing: isSel
                            ? const Icon(LucideIcons.check, size: 14, color: AppColors.primary)
                            : null,
                      ),
                    );
                  }).toList(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Data Type',
                                style: TextStyle(
                                  fontSize: 9,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                _types.firstWhere((t) => t.$1 == _fieldType, orElse: () => _types.first).$2,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const Icon(LucideIcons.chevronDown, size: 13, color: AppColors.primary),
                      ],
                    ),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: TextField(
                controller: _hintCtrl,
                decoration: InputDecoration(labelText: 'Extraction Hint (Optional)',
                  hintText: 'e.g. Full patient name from report header',
                  filled: true, fillColor: fill, border: border, enabledBorder: border,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true, labelStyle: const TextStyle(fontSize: 11)),
                style: const TextStyle(fontSize: 11),
              )),
              const SizedBox(width: 10),
              Row(children: [
                Checkbox(value: _required, onChanged: (v) => setState(() => _required = v ?? false),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
                const Text('Required', style: TextStyle(fontSize: 11)),
              ]),
              const SizedBox(width: 8),
              Row(children: [
                Checkbox(value: _searchable, onChanged: (v) => setState(() => _searchable = v ?? true),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
                const Text('Searchable', style: TextStyle(fontSize: 11)),
              ]),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _adding ? null : _add,
                icon: Icon(_adding ? LucideIcons.loader : LucideIcons.plus, size: 12),
                label: const Text('Add', style: TextStyle(fontSize: 11)),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 12),

        // Fields table header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
            border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
          ),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: Text(
                'FIELD LABEL',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                'KEY',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
            SizedBox(
              width: 96,
              child: Text(
                'TYPE',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
            SizedBox(
              width: 60,
              child: Text(
                'FLAGS',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 10,
                  letterSpacing: 0.5,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
            const SizedBox(width: 32),
          ]),
        ),

        // Fields list
        fieldsAsync.when(
          data: (fields) {
            if (fields.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Icon(LucideIcons.sparkles, size: 24, color: AppColors.primary.withValues(alpha: 0.4)),
                      const SizedBox(height: 8),
                      Text(
                        'No fields configured yet. Add your first field above.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return Container(
              decoration: BoxDecoration(
                border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: fields.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
                ),
                itemBuilder: (_, i) {
                  final f = fields[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      Expanded(
                        flex: 3,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(
                            f.fieldLabel,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                            ),
                          ),
                          if (f.descriptionHint?.isNotEmpty == true) ...[
                            const SizedBox(height: 2),
                            Text(
                              f.descriptionHint!,
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ]),
                      ),
                      Expanded(
                        flex: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            f.fieldKey,
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary.withValues(alpha: isDark ? 0.9 : 0.85),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 96,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: _TypeBadge(f.typeLabel),
                        ),
                      ),
                      SizedBox(
                        width: 60,
                        child: Row(children: [
                          if (f.isRequired)
                            Tooltip(
                              message: 'Required Field',
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: AppColors.error.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Icon(LucideIcons.asterisk, size: 11, color: AppColors.error),
                              ),
                            ),
                          if (f.isSearchable) ...[
                            if (f.isRequired) const SizedBox(width: 4),
                            Tooltip(
                              message: 'Searchable Field',
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: AppColors.success.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Icon(LucideIcons.search, size: 11, color: AppColors.success),
                              ),
                            ),
                          ],
                        ]),
                      ),
                      SizedBox(
                        width: 32,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () async {
                            await ref.read(extractionFieldsFamily(widget.typeId).notifier).deleteField(f.id);
                            await ref.read(documentTypesProvider.notifier).loadTypes();
                          },
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              LucideIcons.trash2,
                              size: 14,
                              color: isDark ? Colors.redAccent.withValues(alpha: 0.8) : const Color(0xFFEF4444),
                            ),
                          ),
                        ),
                      ),
                    ]),
                  );
                },
              ),
            );
          },
          loading: () => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Error: $e'),
        ),
      ]),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final String label;
  const _TypeBadge(this.label);

  Color get _color => switch (label.toLowerCase()) {
    'alphanumeric' || 'alphanumeric (code / id)' => const Color(0xFF6366F1),
    'number' || 'decimal' => const Color(0xFF0284C7),
    'date' => const Color(0xFF10B981),
    'time' => const Color(0xFFF59E0B),
    'date & time' => const Color(0xFF8B5CF6),
    'boolean' => const Color(0xFF06B6D4),
    'currency' => const Color(0xFF059669),
    'select' => const Color(0xFFEC4899),
    _ => AppColors.primary,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color.withValues(alpha: 0.25), width: 0.8),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          color: _color,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _EmptySettingsState extends StatelessWidget {
  final VoidCallback onAdd;
  final bool isDark;
  const _EmptySettingsState({required this.onAdd, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: _cardDecor(isDark),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.08),
            shape: BoxShape.circle,
          ),
          child: const Icon(LucideIcons.filePlus2, size: 32, color: AppColors.primary),
        ),
        const SizedBox(height: 16),
        Text('Create your first document type', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16,
          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
        const SizedBox(height: 6),
        Text('Document types define the schema for extraction. The system will automatically extract only the fields you define — no code changes needed.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, height: 1.4,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
        const SizedBox(height: 20),
        InkWell(
          onTap: onAdd,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : const Color(0xFFCBD5E1),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : AppColors.primary.withValues(alpha: 0.10),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.plus,
                    size: 14,
                    color: isDark ? Colors.white : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'New Document Type',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

// ─── Shared Card Decoration ───────────────────────────────────────────────

BoxDecoration _cardDecor(bool isDark, {bool isSelected = false}) => BoxDecoration(
  color: isSelected
      ? AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.04)
      : (isDark ? AppColors.surfaceDark : Colors.white),
  borderRadius: BorderRadius.circular(12),
  border: isSelected
      ? Border.all(
          color: AppColors.primary.withValues(alpha: isDark ? 0.55 : 0.38),
          width: 1.0,
        )
      : Border.all(color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0)),
  boxShadow: [BoxShadow(
    color: isSelected
        ? AppColors.primary.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: isDark ? 0.12 : 0.03),
    blurRadius: isSelected ? 8 : 10,
    offset: const Offset(0, 2),
  )],
);

// ─── AI Settings Modal ───────────────────────────────────────────────────────

class _AiSettingsModal extends StatefulWidget {
  const _AiSettingsModal();

  @override
  State<_AiSettingsModal> createState() => _AiSettingsModalState();
}

class _AiSettingsModalState extends State<_AiSettingsModal> {
  final TextEditingController _keyCtrl = TextEditingController();
  bool _loading = true;
  bool _testing = false;
  AiConfigModel? _config;
  String? _message;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConfig() async {
    setState(() => _loading = true);
    final cfg = await DocumentService().getAiConfig();
    if (mounted) {
      setState(() {
        _config = cfg;
        _loading = false;
      });
    }
  }

  Future<void> _saveAndTest() async {
    final key = _keyCtrl.text.trim();
    if (key.isEmpty) return;
    setState(() {
      _testing = true;
      _message = null;
    });
    final res = await DocumentService().updateAiConfig(key);
    if (mounted) {
      final isConn = res?['status'] == 'connected';
      setState(() {
        _testing = false;
        _isSuccess = isConn;
        _message = res?['detail'] ?? res?['message'] ?? 'Saved successfully.';
      });
      _loadConfig();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isConnected = _config?.status == 'connected';

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(LucideIcons.sparkles, color: AppColors.primary, size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('OCR Engine Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('Windows OCR Engine (Offline Mode)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () {
                      if (Navigator.of(context, rootNavigator: true).canPop()) {
                        Navigator.of(context, rootNavigator: true).pop();
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
              else ...[
                // Status Box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isConnected
                        ? AppColors.success.withValues(alpha: 0.1)
                        : const Color(0xFFF59E0B).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isConnected
                          ? AppColors.success.withValues(alpha: 0.3)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isConnected ? LucideIcons.checkCircle2 : LucideIcons.shieldAlert,
                        size: 18,
                        color: isConnected ? AppColors.success : const Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isConnected
                                  ? 'Active: ${_config?.provider}'
                                  : 'Active: Local High-Precision OCR (Offline Mode)',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: isConnected ? AppColors.success : const Color(0xFFF59E0B),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isConnected
                                  ? 'Cloud multimodal vision is enabled and active for document reprocessing.'
                                  : 'No internet/key required. Documents are parsed 100% locally with high precision.',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Gemini API Key (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                TextField(
                  controller: _keyCtrl,
                  decoration: InputDecoration(
                    hintText: _config?.isConfigured == true ? _config!.maskedKey : 'Enter AIzaSy... key',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _message!,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _isSuccess ? AppColors.success : AppColors.error,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () {
                        if (Navigator.of(context, rootNavigator: true).canPop()) {
                          Navigator.of(context, rootNavigator: true).pop();
                        }
                      },
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _testing ? null : _saveAndTest,
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                      icon: _testing
                          ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white))
                          : const Icon(LucideIcons.save, size: 14),
                      label: Text(_testing ? 'Connecting...' : 'Save & Connect'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FollowUpBtn extends StatelessWidget {
  final ProjectDocumentModel doc;
  final bool isDark;
  final VoidCallback onPointerDown;
  final VoidCallback onTap;

  const _FollowUpBtn({
    required this.doc,
    required this.isDark,
    required this.onPointerDown,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final count = doc.followupCount;
    final label = count > 0 ? 'Follow Up • $count' : 'Follow Up';

    return Listener(
      onPointerDown: (_) => onPointerDown(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                  : const Color(0xFFF0F9FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF0284C7).withValues(alpha: 0.40)
                    : const Color(0xFFBAE6FD),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.messageSquare,
                  size: 10,
                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

