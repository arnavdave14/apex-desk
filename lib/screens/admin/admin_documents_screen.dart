import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/document_model.dart';
import '../../providers/document_provider.dart';
import '../../theme/app_colors.dart';
import '../../services/document_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

// ─── Top-Level Screen ──────────────────────────────────────────────────────
class AdminDocumentsScreen extends ConsumerStatefulWidget {
  final int initialTabIndex;
  const AdminDocumentsScreen({super.key, this.initialTabIndex = 0});

  @override
  ConsumerState<AdminDocumentsScreen> createState() => _AdminDocumentsScreenState();
}

class _AdminDocumentsScreenState extends ConsumerState<AdminDocumentsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        if (_tabController.index == 1) {
          ref.read(documentListProvider.notifier).loadDocuments();
        } else if (_tabController.index == 2) {
          ref.read(documentTypesProvider.notifier).loadTypes();
        }
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;

    return Scaffold(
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
                const _AllReportsTab(),
                const _DocumentSettingsTab(),
              ],
            ),
          ),
        ]),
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
        // Title row
        Row(children: [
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
            Text('AI-powered extraction · Dynamic schema · Smart search',
              style: TextStyle(fontSize: 11,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)),
          ]),
        ]),
        const SizedBox(height: 6),
        // Modern Animated Tab Bar with Left-to-Right Underline on Hover
        _DocHeaderTabBar(controller: _tabController, isDark: isDark),
      ]),
    );
  }
}

class _DocHeaderTabBar extends StatelessWidget {
  final TabController controller;
  final bool isDark;

  const _DocHeaderTabBar({
    required this.controller,
    required this.isDark,
  });

  static const _tabs = ['Upload Document', 'All Reports', 'Document Settings'];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(_tabs.length, (index) {
            final isSelected = controller.index == index;
            return _DocAnimatedTabItem(
              title: _tabs[index],
              isSelected: isSelected,
              isDark: isDark,
              onTap: () => controller.animateTo(index),
            );
          }),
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
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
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
// TAB 1 — UPLOAD DOCUMENT
// ═══════════════════════════════════════════════════════════════

class _UploadDocumentTab extends ConsumerStatefulWidget {
  final VoidCallback onUploaded;
  const _UploadDocumentTab({required this.onUploaded});

  @override
  ConsumerState<_UploadDocumentTab> createState() => _UploadDocumentTabState();
}

class _UploadDocumentTabState extends ConsumerState<_UploadDocumentTab> {
  PlatformFile? _file;
  Uint8List? _bytes;
  final _titleCtrl = TextEditingController();
  int? _selectedTypeId;

  UploadStep _step = UploadStep.idle;
  String? _errorMsg;
  ProjectDocumentModel? _result;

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
        withData: true,
      );
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      Uint8List? b = f.bytes;
      if (b == null && f.path != null && !kIsWeb) b = await File(f.path!).readAsBytes();
      if (b == null) return;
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
    } catch (e) {
      _show('Error selecting file: $e', isError: true);
    }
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
        ref.read(documentFilterProvider.notifier).update((s) => const DocumentFilterState());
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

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

            if (_step == UploadStep.idle || _step == UploadStep.failed) ...[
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
    final s = file.size;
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
              tooltip: 'Select Document Type',
              onSelected: onTypeChanged,
              itemBuilder: (ctx) => types.map((t) {
                final isSelected = selectedTypeId == t.id;
                return PopupMenuItem<int>(
                  value: t.id,
                  height: 42,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.fileText,
                          size: 15,
                          color: isSelected
                              ? AppColors.primary
                              : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                t.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                  color: isSelected
                                      ? AppColors.primary
                                      : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                                ),
                              ),
                              Text(
                                '${t.fieldsCount} configured fields',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          const Icon(LucideIcons.check, size: 15, color: AppColors.primary),
                      ],
                    ),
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
    (UploadStep.extracting, 'AI Extraction', LucideIcons.sparkles),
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
              Text('Uploaded: ${DateFormat('dd MMM yyyy, hh:mm a').format(doc.createdAt!)}',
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
          Wrap(spacing: 8, runSpacing: 8, children: extracted.entries.take(6).map((e) {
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
      final downloadsDir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      savePath = p.join(downloadsDir.path, doc.originalFilename);
      final file = File(savePath);
      await file.writeAsBytes(bytes);
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(savePath != null ? 'File saved to Downloads: $savePath' : 'Downloaded successfully!'),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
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
  const _AllReportsTab();

  @override
  ConsumerState<_AllReportsTab> createState() => _AllReportsTabState();
}

class _AllReportsTabState extends ConsumerState<_AllReportsTab> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  final List<String> _recentSearches = ['Rajesh Kumar', 'S12345678', 'Hospital Report'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(documentListProvider.notifier).loadDocuments();
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (q.trim().isNotEmpty && !_recentSearches.contains(q.trim())) {
        setState(() {
          _recentSearches.insert(0, q.trim());
          if (_recentSearches.length > 5) _recentSearches.removeLast();
        });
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

  void _pickDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );
    if (range != null) {
      ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(
        dateFrom: () => DateFormat('yyyy-MM-dd').format(range.start),
        dateTo: () => DateFormat('yyyy-MM-dd').format(range.end),
      ));
      ref.read(documentListProvider.notifier).loadDocuments();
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

  Future<void> _handleReplace(ProjectDocumentModel doc) async {
    try {
      final r = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'tiff', 'bmp', 'webp'],
        withData: true,
      );
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      Uint8List? b = f.bytes;
      if (b == null && f.path != null && !kIsWeb) b = await File(f.path!).readAsBytes();
      if (b == null) return;

      _showSnack('Replacing document & re-running AI extraction...');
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final state = ref.watch(documentListProvider);
    final filter = ref.watch(documentFilterProvider);
    final typesAsync = ref.watch(documentTypesProvider);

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
              Text('Recent: ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                color: isDark ? AppColors.textSecondaryDark : const Color(0xFF94A3B8))),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: _recentSearches.map((s) => GestureDetector(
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
                      child: Text(s, style: TextStyle(fontSize: 10,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textPrimaryLight)),
                    ),
                  )).toList()),
                ),
              ),
            ]),
          ],

          const SizedBox(height: 8),

          // Compact filter line
          SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            for (final s in ['All', 'Needs Review', 'Processing', 'Completed', 'Failed']) ...[
              _FilterChip(
                label: s, isSelected: filter.status.toLowerCase() == s.toLowerCase(),
                color: s == 'Completed' ? AppColors.success : s == 'Needs Review' ? AppColors.warning : s == 'Processing' ? AppColors.info : s == 'Failed' ? AppColors.error : AppColors.primary,
                isDark: isDark,
                onTap: () => _applyFilter(status: s),
              ),
              const SizedBox(width: 6),
            ],
            const SizedBox(width: 10),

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
                  child: PopupMenuButton<int?>(
                    position: PopupMenuPosition.under,
                    offset: const Offset(0, 6),
                    tooltip: 'Filter by Document Type',
                    onSelected: (v) => _applyFilter(typeId: () => v),
                    itemBuilder: (ctx) => [
                      PopupMenuItem<int?>(
                        value: null,
                        height: 38,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: filter.documentTypeId == null
                                ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.files,
                                size: 14,
                                color: filter.documentTypeId == null
                                    ? AppColors.primary
                                    : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Type: All',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: filter.documentTypeId == null ? FontWeight.bold : FontWeight.w500,
                                    color: filter.documentTypeId == null
                                        ? AppColors.primary
                                        : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                                  ),
                                ),
                              ),
                              if (filter.documentTypeId == null)
                                const Icon(LucideIcons.check, size: 14, color: AppColors.primary),
                            ],
                          ),
                        ),
                      ),
                      const PopupMenuDivider(height: 8),
                      ...types.map((t) {
                        final isSelected = filter.documentTypeId == t.id;
                        return PopupMenuItem<int?>(
                          value: t.id,
                          height: 38,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? (isDark ? AppColors.primary.withValues(alpha: 0.18) : AppColors.primary.withValues(alpha: 0.08))
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.fileText,
                                  size: 14,
                                  color: isSelected
                                      ? AppColors.primary
                                      : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    t.name,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                      color: isSelected
                                          ? AppColors.primary
                                          : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                                    ),
                                  ),
                                ),
                                if (isSelected)
                                  const Icon(LucideIcons.check, size: 14, color: AppColors.primary),
                              ],
                            ),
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

            // Date Range button
            OutlinedButton.icon(
              onPressed: _pickDateRange,
              icon: const Icon(LucideIcons.calendar, size: 12),
              label: Text(filter.dateFrom != null ? '${filter.dateFrom} → ${filter.dateTo ?? ""}' : 'Date ▾',
                style: const TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                side: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            if (filter.dateFrom != null) ...[
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 12),
                tooltip: 'Clear Date Filter',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                onPressed: () {
                  ref.read(documentFilterProvider.notifier).update((s) => s.copyWith(dateFrom: () => null, dateTo: () => null));
                  ref.read(documentListProvider.notifier).loadDocuments();
                },
              ),
            ],
          ])),
        ]),
      ),

      // ── Document List ──
      Expanded(
        child: state.isLoading
            ? const Center(child: CircularProgressIndicator())
            : state.documents.isEmpty
                ? _EmptyState(isDark: isDark, hasSearch: _searchCtrl.text.isNotEmpty)
                : ListView.separated(
                    padding: const EdgeInsets.all(18),
                    itemCount: state.documents.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final doc = state.documents[i];
                      return _DocumentCard(
                        doc: doc,
                        searchQuery: _searchCtrl.text.trim(),
                        isDark: isDark,
                        onView: () => _openView(doc),
                        onEdit: () => _openEdit(doc),
                        onReprocess: () => _handleReprocess(doc),
                        onReplace: () => _handleReplace(doc),
                        onDownload: () => _download(doc),
                        onDelete: () => _confirmDelete(doc),
                      );
                    },
                  ),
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? color : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? color : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0))),
        ),
        child: Text(label, style: TextStyle(
          fontSize: 11, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.white : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
        )),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  final ProjectDocumentModel doc;
  final String searchQuery;
  final bool isDark;
  final VoidCallback onView, onEdit, onReprocess, onReplace, onDownload, onDelete;
  const _DocumentCard({
    required this.doc,
    required this.searchQuery,
    required this.isDark,
    required this.onView,
    required this.onEdit,
    required this.onReprocess,
    required this.onReplace,
    required this.onDownload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final extracted = doc.extractedData;
    final fields = doc.fieldsSchema;

    return Container(
      decoration: _cardDecor(isDark),
      padding: const EdgeInsets.all(12),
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
            if (doc.createdAt != null) ...[
              const SizedBox(width: 8),
              Text('·  ${DateFormat('dd MMM yyyy').format(doc.createdAt!)}',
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
                  highlightQuery: searchQuery,
                  isDark: isDark,
                ),
            ],
            if (fields.isEmpty) for (final e in extracted.entries.take(5))
              _FieldChip(
                label: e.key,
                value: '${e.value}',
                confidence: doc.confidenceFor(e.key),
                highlightQuery: searchQuery,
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

        // Actions
        Column(mainAxisSize: MainAxisSize.min, children: [
          _ActionBtn(LucideIcons.eye, 'View Document', AppColors.primary, onView),
          _ActionBtn(LucideIcons.sparkles, 'Reprocess Extraction', AppColors.accent, onReprocess),
          _ActionBtn(LucideIcons.edit2, 'Edit Extracted Data', AppColors.warning, onEdit),
          _ActionBtn(LucideIcons.refreshCw, 'Replace Document', AppColors.secondary, onReplace),
          _ActionBtn(LucideIcons.download, 'Download', AppColors.success, onDownload),
          _ActionBtn(LucideIcons.trash2, 'Delete', AppColors.error, onDelete),
        ]),
      ]),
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

    return Container(
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isMatch
            ? (isDark ? const Color(0xFF3B2F0B) : const Color(0xFFFEF9C3))
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isMatch
              ? (isDark ? const Color(0xFFCA8A04) : const Color(0xFFFACC15))
              : (isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$label: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                color: isDark ? AppColors.textSecondaryDark : const Color(0xFF64748B))),
              TextSpan(text: value, style: TextStyle(fontSize: 11, fontWeight: isMatch ? FontWeight.bold : FontWeight.w600,
                color: isMatch ? (isDark ? const Color(0xFFFDE047) : const Color(0xFF854D0E)) : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight))),
            ]),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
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
      message: 'AI Extraction Confidence: $pct%',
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

class _ActionBtn extends StatelessWidget {
  final IconData icon;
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
        child: Icon(icon, size: 14, color: color),
      ),
    ),
  );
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

class _DocumentViewModal extends ConsumerStatefulWidget {
  final ProjectDocumentModel doc;
  const _DocumentViewModal({required this.doc});

  @override
  ConsumerState<_DocumentViewModal> createState() => _DocumentViewModalState();
}

class _DocumentViewModalState extends ConsumerState<_DocumentViewModal> {
  final TransformationController _transformCtrl = TransformationController();
  late ProjectDocumentModel _currentDoc;
  late Map<String, dynamic> _initialExtracted;
  late Map<String, dynamic> _currentExtracted;
  final Set<String> _manuallyEditedKeys = {};
  String? _editingFieldKey;
  final TextEditingController _inlineEditCtrl = TextEditingController();

  bool _isReprocessing = false;
  bool _isSaving = false;
  Uint8List? _docBytes;
  bool _loadingBytes = true;
  String? _loadError;
  double _zoom = 1.0;
  bool _showOcr = false;
  String? _highlightedSource;
  List<Map<String, dynamic>> _ocrWords = [];
  int _ocrImgWidth = 0;
  int _ocrImgHeight = 0;
  bool _enableSelectableOverlay = true;

  @override
  void initState() {
    super.initState();
    _currentDoc = widget.doc;
    _initialExtracted = Map<String, dynamic>.from(widget.doc.extractedData);
    _currentExtracted = Map<String, dynamic>.from(widget.doc.extractedData);
    _loadFileBytes();
    _loadOcrWords();
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    _inlineEditCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOcrWords() async {
    try {
      final data = await DocumentService().getDocumentOcrWords(_currentDoc.id);
      if (mounted && data != null) {
        setState(() {
          _ocrWords = (data['words'] as List?)?.map((w) => Map<String, dynamic>.from(w)).toList() ?? [];
          _ocrImgWidth = data['width'] ?? 0;
          _ocrImgHeight = data['height'] ?? 0;
        });
      }
    } catch (e) {
      debugPrint('Could not load OCR words: $e');
    }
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

  Future<void> _loadFileBytes() async {
    setState(() {
      _loadingBytes = true;
      _loadError = null;
    });
    try {
      final bytes = await DocumentService().downloadDocumentPreviewBytes(_currentDoc.id);
      if (mounted) {
        setState(() {
          _docBytes = bytes;
          _loadingBytes = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e.toString();
          _loadingBytes = false;
        });
      }
    }
  }

  void _zoomIn() {
    setState(() {
      _zoom = (_zoom + 0.25).clamp(0.5, 4.0);
      _transformCtrl.value = Matrix4.identity()..scale(_zoom);
    });
  }

  void _zoomOut() {
    setState(() {
      _zoom = (_zoom - 0.25).clamp(0.5, 4.0);
      _transformCtrl.value = Matrix4.identity()..scale(_zoom);
    });
  }

  void _resetZoom() {
    setState(() {
      _zoom = 1.0;
      _transformCtrl.value = Matrix4.identity();
    });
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

    try {
      final updated = await ref.read(documentListProvider.notifier).updateExtractedData(
        docId: _currentDoc.id,
        extractedData: _currentExtracted,
        status: 'Verified',
      );

      if (mounted) {
        if (updated != null) {
          setState(() {
            _currentDoc = updated;
            _initialExtracted = Map<String, dynamic>.from(updated.extractedData);
            _currentExtracted = Map<String, dynamic>.from(updated.extractedData);
            _editingFieldKey = null;
            _isSaving = false;
          });

          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Document data saved and marked Verified in PostgreSQL!'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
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

  final Set<int> _selectedWordIndices = {};
  Offset? _dragStartPos;
  int? _startWordIndex;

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

  List<Widget> _buildContinuousLineHighlights(double scaleX, double scaleY) {
    if (_selectedWordIndices.isEmpty) return const [];

    final Map<int, List<Map<String, dynamic>>> lineGroups = {};
    for (final idx in _selectedWordIndices) {
      if (idx < 0 || idx >= _ocrWords.length) continue;
      final w = _ocrWords[idx];
      final lineId = (w['line_id'] as num?)?.toInt() ?? idx;
      lineGroups.putIfAbsent(lineId, () => []).add(w);
    }

    final List<Widget> highlightBars = [];
    for (final words in lineGroups.values) {
      if (words.isEmpty) continue;
      double minX = double.infinity;
      double maxX = -double.infinity;
      double minY = double.infinity;
      double maxH = 0;

      for (final w in words) {
        final wx = (w['x'] as num).toDouble() * scaleX;
        final wy = (w['y'] as num).toDouble() * scaleY;
        final ww = (w['w'] as num).toDouble() * scaleX;
        final wh = (w['h'] as num).toDouble() * scaleY;
        if (wx < minX) minX = wx;
        if (wx + ww > maxX) maxX = wx + ww;
        if (wy < minY) minY = wy;
        if (wh > maxH) maxH = wh;
      }

      highlightBars.add(
        Positioned(
          left: minX - 1,
          top: minY,
          width: (maxX - minX + 2).clamp(4.0, 1200.0),
          height: maxH.clamp(4.0, 150.0),
          child: IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      );
    }
    return highlightBars;
  }

  void _copySelectedText() {
    if (_selectedWordIndices.isEmpty) return;
    final sortedIndices = _selectedWordIndices.toList()
      ..sort((a, b) {
        final wa = _ocrWords[a];
        final wb = _ocrWords[b];
        final la = (wa['line_id'] as num?)?.toInt() ?? 0;
        final lb = (wb['line_id'] as num?)?.toInt() ?? 0;
        if (la != lb) return la.compareTo(lb);
        final xa = (wa['x'] as num).toDouble();
        final xb = (wb['x'] as num).toDouble();
        return xa.compareTo(xb);
      });
    final fullText = sortedIndices
        .map((i) => (_ocrWords[i]['text'] as String? ?? '').trim())
        .where((s) => s.isNotEmpty)
        .join(' ');
    if (fullText.isNotEmpty) {
      Clipboard.setData(ClipboardData(text: fullText));
      _showCopyToast(fullText);
      setState(() {
        _selectedWordIndices.clear();
      });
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
    if (_loadingBytes) {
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

    if (_loadError != null || _docBytes == null) {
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

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            HardwareKeyboard.instance.isControlPressed &&
            event.logicalKey == LogicalKeyboardKey.keyC) {
          if (_selectedWordIndices.isNotEmpty) {
            _copySelectedText();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: ClipRect(
        child: Container(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _transformCtrl,
                minScale: 0.5,
                maxScale: 5.0,
                panEnabled: !_enableSelectableOverlay,
                scaleEnabled: true,
                boundaryMargin: const EdgeInsets.all(100),
                onInteractionUpdate: (_) {
                  final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
                  if ((currentScale - _zoom).abs() > 0.05) {
                    setState(() => _zoom = currentScale);
                  }
                },
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.15),
                          blurRadius: 20,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: AspectRatio(
                        aspectRatio: docAspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(
                              _docBytes!,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (ctx, _, __) => _buildPdfFallback(isDark),
                            ),
                            if (_enableSelectableOverlay && _ocrWords.isNotEmpty && hasDimensions)
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final renderW = constraints.maxWidth;
                                  final renderH = constraints.maxHeight;
                                  final scaleX = renderW / _ocrImgWidth;
                                  final scaleY = renderH / _ocrImgHeight;

                                  return MouseRegion(
                                    cursor: SystemMouseCursors.text,
                                    child: Listener(
                                      behavior: HitTestBehavior.opaque,
                                      onPointerDown: (event) {
                                        _dragStartPos = event.localPosition;
                                        _startWordIndex = null;
                                        final pos = event.localPosition;

                                        for (int i = 0; i < _ocrWords.length; i++) {
                                          final w = _ocrWords[i];
                                          final wx = (w['x'] as num).toDouble() * scaleX;
                                          final wy = (w['y'] as num).toDouble() * scaleY;
                                          final ww = (w['w'] as num).toDouble() * scaleX;
                                          final wh = (w['h'] as num).toDouble() * scaleY;
                                          final rect = Rect.fromLTWH(wx - 2, wy - 2, ww + 4, wh + 4);
                                          if (rect.contains(pos)) {
                                            _startWordIndex = i;
                                            setState(() {
                                              _selectedWordIndices
                                                ..clear()
                                                ..add(i);
                                            });
                                            return;
                                          }
                                        }
                                        if (_selectedWordIndices.isNotEmpty) {
                                          setState(() => _selectedWordIndices.clear());
                                        }
                                      },
                                      onPointerMove: (event) {
                                        if (_dragStartPos == null) return;
                                        final currentPos = event.localPosition;
                                        final dist = (currentPos - _dragStartPos!).distance;
                                        if (dist > 3) {
                                          final dragRect = Rect.fromPoints(_dragStartPos!, currentPos);
                                          final newSelected = <int>{};

                                          int? currentHoverIndex;
                                          for (int i = 0; i < _ocrWords.length; i++) {
                                            final w = _ocrWords[i];
                                            final wx = (w['x'] as num).toDouble() * scaleX;
                                            final wy = (w['y'] as num).toDouble() * scaleY;
                                            final ww = (w['w'] as num).toDouble() * scaleX;
                                            final wh = (w['h'] as num).toDouble() * scaleY;
                                            final rect = Rect.fromLTWH(wx - 2, wy - 2, ww + 4, wh + 4);
                                            if (rect.contains(currentPos)) {
                                              currentHoverIndex = i;
                                            }
                                            if (dragRect.overlaps(rect)) {
                                              newSelected.add(i);
                                            }
                                          }

                                          if (_startWordIndex != null && currentHoverIndex != null) {
                                            final minIdx = _startWordIndex! < currentHoverIndex ? _startWordIndex! : currentHoverIndex;
                                            final maxIdx = _startWordIndex! > currentHoverIndex ? _startWordIndex! : currentHoverIndex;
                                            for (int i = minIdx; i <= maxIdx; i++) {
                                              newSelected.add(i);
                                            }
                                          }

                                          if (newSelected.isNotEmpty && !setEquals(newSelected, _selectedWordIndices)) {
                                            setState(() {
                                              _selectedWordIndices
                                                ..clear()
                                                ..addAll(newSelected);
                                            });
                                          }
                                        }
                                      },
                                      onPointerUp: (event) {
                                        // Text remains selected & highlighted. Only copies when Ctrl+C or Copy button is pressed.
                                        setState(() {
                                          _dragStartPos = null;
                                          _startWordIndex = null;
                                        });
                                      },
                                      child: Stack(
                                        children: _buildContinuousLineHighlights(scaleX, scaleY),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_selectedWordIndices.isNotEmpty)
                Positioned(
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
                              '${_selectedWordIndices.length} words · Press Ctrl+C to Copy',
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
                ),
              if (_currentDoc.isPdf)
                Positioned(
                  bottom: 12,
                  left: 16,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.black : Colors.white).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.fileText, size: 12, color: Color(0xFFEF4444)),
                        const SizedBox(width: 6),
                        Text(
                          'PDF Preview (Page 1)${_enableSelectableOverlay ? ' · Drag to Select Text (Ctrl+C to Copy)' : ''}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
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
        final canClose = await _handleCloseAttempt();
        if (canClose && mounted) {
          Navigator.of(context, rootNavigator: true).pop();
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
            if (_selectedWordIndices.isNotEmpty) {
              _copySelectedText();
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () {
            if (_selectedWordIndices.isNotEmpty) {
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

                    // 2. Reprocess button
                    OutlinedButton.icon(
                      onPressed: _isReprocessing
                          ? null
                          : () async {
                              setState(() => _isReprocessing = true);
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                content: Text('Reprocessing extraction with latest schema...'),
                                duration: Duration(seconds: 2),
                              ));
                              final updated = await ref.read(documentListProvider.notifier).reprocessDoc(_currentDoc.id);
                              if (mounted) {
                                setState(() {
                                  _isReprocessing = false;
                                  if (updated != null) {
                                    _currentDoc = updated;
                                    _initialExtracted = Map<String, dynamic>.from(updated.extractedData);
                                    _currentExtracted = Map<String, dynamic>.from(updated.extractedData);
                                    _manuallyEditedKeys.clear();
                                    _editingFieldKey = null;
                                  }
                                });
                                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                  content: Text('Extraction updated successfully!'),
                                  backgroundColor: AppColors.success,
                                  duration: Duration(seconds: 2),
                                ));
                              }
                            },
                      icon: _isReprocessing
                          ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5))
                          : const Icon(LucideIcons.sparkles, size: 12),
                      label: Text(_isReprocessing ? 'Extracting...' : 'Reprocess', style: const TextStyle(fontSize: 11)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                    ),
                    const SizedBox(width: 6),

                    // 3. Close (X) button with dirty guard
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 16),
                      tooltip: 'Close modal',
                      onPressed: () async {
                        final canClose = await _handleCloseAttempt();
                        if (canClose && mounted) {
                          Navigator.of(context, rootNavigator: true).pop();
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
                          Text(_showOcr ? 'Raw OCR Content' : 'Document Preview',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          if (!_showOcr && !doc.isPdf) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${(_zoom * 100).toInt()}%',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          IconButton(
                            icon: const Icon(LucideIcons.zoomIn, size: 14),
                            tooltip: 'Zoom In (+)',
                            onPressed: _zoomIn,
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.zoomOut, size: 14),
                            tooltip: 'Zoom Out (-)',
                            onPressed: _zoomOut,
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.maximize2, size: 14),
                            tooltip: 'Fit / Reset 100%',
                            onPressed: _resetZoom,
                          ),
                          IconButton(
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
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(
                                  _enableSelectableOverlay
                                      ? 'Lens Copy Mode ON: Mouse se text drag/click karke copy kar sakte hain.'
                                      : 'Lens Copy Mode OFF: Standard Pan/Zoom mode active.',
                                ),
                                duration: const Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ));
                            },
                          ),
                          IconButton(
                            icon: Icon(_showOcr ? LucideIcons.image : LucideIcons.scanText, size: 14),
                            tooltip: _showOcr ? 'Show Image Preview' : 'Show OCR Text',
                            onPressed: () => setState(() => _showOcr = !_showOcr),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.download, size: 14),
                            tooltip: 'Download Original File',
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
                          // Extra custom fields added by user not in schema
                          for (final e in extracted.entries) ...[
                            if (!fields.any((f) => f.fieldKey == e.key))
                              _ExtractedRow(
                                keyName: e.key,
                                label: e.key,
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
                            _ExtractedRow(
                              keyName: e.key,
                              label: e.key,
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

                        const SizedBox(height: 12),
                        // + Add Custom Field Button
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _showAddCustomFieldDialog,
                            icon: const Icon(LucideIcons.plus, size: 13),
                            label: const Text('Add Custom Field', style: TextStyle(fontSize: 11)),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary, width: 0.8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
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
                          editController.text = data.text!;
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
              tooltip: 'Revert to AI extracted: "$originalValue"',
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
    for (final c in _ctrls.values) c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final data = {for (final e in _ctrls.entries) e.key: e.value.text.trim()};
    final updated = await ref.read(documentListProvider.notifier).updateExtractedData(
      docId: widget.doc.id, title: _titleCtrl.text.trim(), extractedData: data,
    );
    if (mounted) {
      setState(() => _saving = false);
      if (Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      final ok = updated != null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok ? 'Changes saved.' : 'Failed to save.'),
        backgroundColor: ok ? AppColors.success : AppColors.error,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fields = widget.doc.fieldsSchema;
    final fill = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)));

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(LucideIcons.edit2, color: AppColors.primary, size: 16),
              const SizedBox(width: 8),
              Text('Edit Extracted Data — ${widget.doc.docUniqueId}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const Spacer(),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 16),
                onPressed: () {
                  if (Navigator.of(context, rootNavigator: true).canPop()) {
                    Navigator.of(context, rootNavigator: true).pop();
                  }
                },
              ),
            ]),
            const Divider(height: 18),
            Expanded(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Document Title', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
              const SizedBox(height: 4),
              TextField(controller: _titleCtrl,
                decoration: InputDecoration(filled: true, fillColor: fill, border: border, enabledBorder: border,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10))),
              const SizedBox(height: 14),
              const Text('Extracted Fields', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              const SizedBox(height: 8),
              if (fields.isNotEmpty)
                for (final f in fields) ...[
                  if (_ctrls.containsKey(f.fieldKey)) ...[
                    Text(f.fieldLabel,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                    const SizedBox(height: 4),
                    TextField(
                      controller: _ctrls[f.fieldKey]!,
                      decoration: InputDecoration(
                        hintText: f.typeLabel,
                        filled: true, fillColor: fill, border: border, enabledBorder: border,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ]
              else
                for (final e in _ctrls.entries) ...[
                  Text(e.key, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.primary)),
                  const SizedBox(height: 4),
                  TextField(controller: e.value,
                    decoration: InputDecoration(filled: true, fillColor: fill, border: border, enabledBorder: border,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9))),
                  const SizedBox(height: 10),
                ],
            ]))),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: _saving
                    ? null
                    : () {
                        if (Navigator.of(context, rootNavigator: true).canPop()) {
                          Navigator.of(context, rootNavigator: true).pop();
                        }
                      },
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                child: Text(_saving ? 'Saving...' : 'Save Changes'),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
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

    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(LucideIcons.filePlus2, color: AppColors.primary, size: 18),
          SizedBox(width: 8),
          Text('New Document Type', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ]),
        content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: nameCtrl,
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
            onPressed: () {
              if (Navigator.of(ctx, rootNavigator: true).canPop()) {
                Navigator.of(ctx, rootNavigator: true).pop();
              }
            },
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              if (Navigator.of(ctx, rootNavigator: true).canPop()) {
                Navigator.of(ctx, rootNavigator: true).pop();
              }
              final created = await ref.read(documentTypesProvider.notifier).addType(
                name: name, description: descCtrl.text.trim(),
              );
              if (created != null && mounted) {
                setState(() => _openTypeId = created.id);
              }
            },
            child: const Text('Create'),
          ),
        ],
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
              Text('Document Types & Fields · Configure dynamic fields for automated AI extraction.',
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

            // AI Vision Engine Setup Button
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
                      'AI Engine Setup',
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
        color: isSelected ? AppColors.primary.withValues(alpha: 0.07) : (isDark ? AppColors.surfaceDark : Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? AppColors.primary : (isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0)),
          width: isSelected ? 1.5 : 1,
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

  Future<void> _add() async {
    final label = _labelCtrl.text.trim();
    String key = _keyCtrl.text.trim().toLowerCase().replaceAll(' ', '_');
    if (key.isEmpty && label.isNotEmpty) {
      key = label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').trim();
    }
    if (key.isEmpty || label.isEmpty) return;

    setState(() => _adding = true);
    await ref.read(extractionFieldsFamily(widget.typeId).notifier).addField(
      fieldKey: key, fieldLabel: label, fieldType: _fieldType,
      descriptionHint: _hintCtrl.text.trim(),
      isRequired: _required, isSearchable: _searchable,
    );
    await ref.read(documentTypesProvider.notifier).loadTypes();
    setState(() {
      _adding = false; _keyCtrl.clear(); _labelCtrl.clear(); _hintCtrl.clear();
      _required = false; _searchable = true; _fieldType = 'text';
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
            Text('AI will extract ONLY these configured fields when a document of this type is uploaded.',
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
            const Text('+ Add Field', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: AppColors.primary)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(flex: 3, child: TextField(
                controller: _labelCtrl,
                onChanged: (v) {
                  if (_keyCtrl.text.isEmpty || _keyCtrl.text == v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')) {
                    _keyCtrl.text = v.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
                  }
                },
                decoration: InputDecoration(labelText: 'Field Label *', hintText: 'e.g. Patient Name',
                  filled: true, fillColor: fill, border: border, enabledBorder: border,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  isDense: true, labelStyle: const TextStyle(fontSize: 11)),
                style: const TextStyle(fontSize: 12),
              )),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: TextField(
                controller: _keyCtrl,
                decoration: InputDecoration(labelText: 'Field Key', hintText: 'e.g. patient_name',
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
                  offset: const Offset(0, 4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  elevation: 8,
                  onSelected: (val) => setState(() => _fieldType = val),
                  itemBuilder: (ctx) => _types.map((t) {
                    final isSel = _fieldType == t.$1;
                    return PopupMenuItem<String>(
                      value: t.$1,
                      height: 38,
                      child: Row(
                        children: [
                          Text(
                            t.$2,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                              color: isSel
                                  ? AppColors.primary
                                  : (isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight),
                            ),
                          ),
                          const Spacer(),
                          if (isSel)
                            const Icon(LucideIcons.check, size: 14, color: AppColors.primary),
                        ],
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
                decoration: InputDecoration(labelText: 'AI Hint (Optional)',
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
        Text('Document types define the schema for AI extraction. The system will automatically extract only the fields you define — no code changes needed.',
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

BoxDecoration _cardDecor(bool isDark) => BoxDecoration(
  color: isDark ? AppColors.surfaceDark : Colors.white,
  borderRadius: BorderRadius.circular(12),
  border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0)),
  boxShadow: [BoxShadow(
    color: Colors.black.withValues(alpha: isDark ? 0.12 : 0.03),
    blurRadius: 10, offset: const Offset(0, 2),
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
                        Text('AI Vision Engine Settings', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text('Google Gemini Multimodal & Local OCR Engine', style: TextStyle(fontSize: 11, color: Colors.grey)),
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
