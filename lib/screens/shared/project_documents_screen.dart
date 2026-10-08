import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../models/document_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/document_provider.dart';
import '../../services/document_service.dart';
import '../../services/document_storage_service.dart';
import '../../theme/app_colors.dart';
import '../../utils/workspace_utils.dart';
import '../../widgets/common/apex_action_menu.dart';
import '../../widgets/premium/premium_skeleton.dart';
import '../../widgets/premium/toast_service.dart';
import '../../widgets/project/project_detail_components.dart';

class ProjectDocumentsScreen extends ConsumerStatefulWidget {
  final dynamic projectId;
  final String projectName;
  final bool isEmbedded;

  const ProjectDocumentsScreen({
    super.key,
    required this.projectId,
    required this.projectName,
    this.isEmbedded = false,
  });

  @override
  ConsumerState<ProjectDocumentsScreen> createState() =>
      _ProjectDocumentsScreenState();
}

class _ProjectDocumentsScreenState
    extends ConsumerState<ProjectDocumentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedScope = 'all'; // 'all' or 'my'
  String _selectedType = 'All'; // 'All', 'PDF', 'Images', 'Other'
  String _selectedDatePreset = 'All Dates';
  String? _selectedUploader; // null means all
  DateTimeRange? _customDateRange;

  String get _projectIdStr => widget.projectId.toString();
  int get _numericProjectId => int.tryParse(_projectIdStr) ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyFilters();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _applyFilters() {
    final notifier =
        ref.read(projectDocumentListFamily(_projectIdStr).notifier);

    DateTime? dateFrom;
    DateTime? dateTo;
    final now = DateTime.now();

    switch (_selectedDatePreset) {
      case 'Today':
        dateFrom = DateTime(now.year, now.month, now.day);
        dateTo = DateTime(now.year, now.month, now.day, 23, 59, 59);
        break;
      case 'Yesterday':
        final y = now.subtract(const Duration(days: 1));
        dateFrom = DateTime(y.year, y.month, y.day);
        dateTo = DateTime(y.year, y.month, y.day, 23, 59, 59);
        break;
      case 'Last 7 Days':
        dateFrom = now.subtract(const Duration(days: 7));
        dateTo = now;
        break;
      case 'Last 30 Days':
        dateFrom = now.subtract(const Duration(days: 30));
        dateTo = now;
        break;
      case 'This Month':
        dateFrom = DateTime(now.year, now.month, 1);
        dateTo = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
        break;
      case 'Previous Month':
        dateFrom = DateTime(now.year, now.month - 1, 1);
        dateTo = DateTime(now.year, now.month, 0, 23, 59, 59);
        break;
      case 'Custom Range':
        if (_customDateRange != null) {
          dateFrom = _customDateRange!.start;
          dateTo = DateTime(
            _customDateRange!.end.year,
            _customDateRange!.end.month,
            _customDateRange!.end.day,
            23,
            59,
            59,
          );
        }
        break;
      default:
        dateFrom = null;
        dateTo = null;
    }

    final currentUser = ref.read(currentUserProvider).value;
    final int? filterUploadedById = _selectedScope == 'my'
        ? (int.tryParse(currentUser?.employeeId ?? '') ??
            int.tryParse(currentUser?.uid ?? ''))
        : null;
    final String? filterUploadedBy =
        _selectedScope == 'my' ? currentUser?.name : _selectedUploader;

    final filter = ProjectDocumentFilterState(
      searchQuery: _searchController.text.trim(),
      uploadedById: filterUploadedById,
      uploadedBy: filterUploadedBy,
      onlyMyUploads: _selectedScope == 'my',
      dateFrom: dateFrom != null
          ? DateFormat('yyyy-MM-dd HH:mm:ss').format(dateFrom)
          : null,
      dateTo: dateTo != null
          ? DateFormat('yyyy-MM-dd HH:mm:ss').format(dateTo)
          : null,
    );

    notifier.updateFilter(filter);
  }

  // Check if current user can mutate (edit/replace/delete) doc
  bool _canModifyDoc(ProjectDocumentModel doc) {
    final user = ref.read(currentUserProvider).value;
    if (user == null) return false;
    final role = user.role.toLowerCase();
    if (role == 'admin') return true;
    if (doc.uploadedByName.isNotEmpty &&
        doc.uploadedByName.toLowerCase() == user.name.toLowerCase()) {
      return true;
    }
    final int? currentEmpNumericId = int.tryParse(user.employeeId ?? '') ??
        int.tryParse(user.uid);
    if (doc.uploadedById != null && doc.uploadedById == currentEmpNumericId) {
      return true;
    }
    return false;
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _showUploadDialog() async {
    final result = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => _UploadDocumentDialog(
        projectId: _numericProjectId,
        projectName: widget.projectName,
      ),
    );

    if (result == true && mounted) {
      ref
          .read(projectDocumentListFamily(_projectIdStr).notifier)
          .refresh();
      ToastService.show(
        context,
        message: 'Document uploaded successfully',
        type: ToastType.success,
      );
    }
  }

  Future<void> _previewDocument(ProjectDocumentModel doc) async {
    showWorkspaceDialog<void>(
      context: context,
      builder: (ctx) => _DocumentPreviewDialog(doc: doc),
    );
  }

  Future<void> _downloadDocument(ProjectDocumentModel doc) async {
    try {
      ToastService.show(
        context,
        message: 'Downloading ${doc.originalFilename.isNotEmpty ? doc.originalFilename : doc.title}...',
        type: ToastType.info,
      );

      final bytes =
          await DocumentService().downloadDocumentBytes(doc.id);
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          ToastService.show(
            context,
            message: 'Failed to download document file.',
            type: ToastType.error,
          );
        }
        return;
      }

      final fileName = doc.originalFilename.isNotEmpty
          ? doc.originalFilename
          : '${doc.title.replaceAll(RegExp(r'[^\w\.-]'), '_')}.pdf';
      final savedFile =
          await DocumentStorageService.instance.saveDownloadFile(fileName, bytes);

      if (mounted) {
        ToastService.show(
          context,
          message: 'Saved to Downloads: ${savedFile.path}',
          type: ToastType.success,
        );
      }

      // Automatically reveal in file explorer if desktop
      await DocumentStorageService.instance.openFileInExplorer(savedFile.path);
    } catch (e) {
      if (mounted) {
        ToastService.show(
          context,
          message: 'Error saving document: $e',
          type: ToastType.error,
        );
      }
    }
  }

  Future<void> _showDetailsDialog(ProjectDocumentModel doc) async {
    showWorkspaceDialog<void>(
      context: context,
      builder: (ctx) => _DocumentDetailsDialog(
        doc: doc,
        canModify: _canModifyDoc(doc),
        onPreview: () => _previewDocument(doc),
        onDownload: () => _downloadDocument(doc),
        onEdit: () => _editDocument(doc),
        onReplace: () => _replaceDocument(doc),
        onDelete: () => _deleteDocument(doc),
      ),
    );
  }

  Future<void> _editDocument(ProjectDocumentModel doc) async {
    final result = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => _EditDocumentDialog(doc: doc),
    );

    if (result == true && mounted) {
      ref
          .read(projectDocumentListFamily(_projectIdStr).notifier)
          .refresh();
      ToastService.show(
        context,
        message: 'Document metadata updated successfully',
        type: ToastType.success,
      );
    }
  }

  Future<void> _replaceDocument(ProjectDocumentModel doc) async {
    final result = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => _ReplaceDocumentDialog(doc: doc),
    );

    if (result == true && mounted) {
      ref
          .read(projectDocumentListFamily(_projectIdStr).notifier)
          .refresh();
      ToastService.show(
        context,
        message: 'Document file replaced successfully',
        type: ToastType.success,
      );
    }
  }

  Future<void> _deleteDocument(ProjectDocumentModel doc) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(LucideIcons.trash2,
                  size: 20, color: AppColors.error),
            ),
            const SizedBox(width: 12),
            const Text(
              'Delete Document',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${doc.title}"?\nThis action cannot be undone.',
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white70 : const Color(0xFF475569),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final success = await DocumentService().deleteDocument(doc.id);
      if (mounted) {
        if (success) {
          ref
              .read(projectDocumentListFamily(_projectIdStr).notifier)
              .refresh();
          ToastService.show(
            context,
            message: 'Document deleted successfully',
            type: ToastType.success,
          );
        } else {
          ToastService.show(
            context,
            message: 'Failed to delete document',
            type: ToastType.error,
          );
        }
      }
    }
  }

  void _shareDocument(ProjectDocumentModel doc) {
    ToastService.show(
      context,
      message: 'Document link copied to clipboard',
      type: ToastType.info,
    );
  }

  // ── Build Methods ─────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final docState =
        ref.watch(projectDocumentListFamily(_projectIdStr));

    final content = _buildMainContent(context, isDark, docState);

    if (widget.isEmbedded) {
      return content;
    }

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Documents',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            Text(
              widget.projectName,
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: content,
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    bool isDark,
    DocumentListState docState,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── 1. Document Header ──────────────────────────────────────────────
        _buildDocumentHeader(isDark),
        const SizedBox(height: 18),

        // ── 2. Scope Selector (All Documents / My Uploads) ──────────────────
        _buildScopeSelector(isDark, docState),
        const SizedBox(height: 16),

        // ── 3. Search and Filters Bar ───────────────────────────────────────
        _buildSearchAndFilters(isDark, docState),
        const SizedBox(height: 16),

        // ── 4. Document List / States ───────────────────────────────────────
        _buildDocumentListArea(isDark, docState),
      ],
    );
  }

  Widget _buildDocumentHeader(bool isDark) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Project Documents & Files',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Specifications, briefs, design assets and deliverables',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        OutlinedButton.icon(
          onPressed: _showUploadDialog,
          icon: const Icon(LucideIcons.plus, size: 15),
          label: const Text(
            'Upload Document',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: isDark ? AppColors.primaryLight : AppColors.primary,
            backgroundColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
            side: BorderSide(
              color: isDark
                  ? AppColors.primaryLight.withValues(alpha: 0.4)
                  : AppColors.primary.withValues(alpha: 0.45),
              width: 1.0,
            ),
            elevation: 0,
            minimumSize: const Size(0, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScopeSelector(bool isDark, DocumentListState docState) {
    final currentUser = ref.watch(currentUserProvider).value;
    final currentUserName = currentUser?.name.toLowerCase() ?? '';
    final myUploadsCount = docState.documents
        .where((d) =>
            (d.uploadedByName.isNotEmpty &&
                d.uploadedByName.toLowerCase() == currentUserName))
        .length;

    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 310,
        height: 40,
        child: SlidingScopeSelector(
          isOnlyMyTasks: _selectedScope == 'my',
          allTasksCount: docState.totalCount,
          myTasksCount: myUploadsCount,
          isDark: isDark,
          firstLabel: 'All Documents',
          secondLabel: 'My Uploads',
          firstIcon: LucideIcons.files,
          secondIcon: LucideIcons.user,
          onSelectionChanged: (bool isMy) {
            setState(() {
              _selectedScope = isMy ? 'my' : 'all';
            });
            _applyFilters();
          },
        ),
      ),
    );
  }

  Widget _buildSearchAndFilters(bool isDark, DocumentListState docState) {
    // Unique list of uploaders from existing docs
    final uploaderSet = <String>{};
    for (final doc in docState.documents) {
      if (doc.uploadedByName.isNotEmpty) {
        uploaderSet.add(doc.uploadedByName);
      }
    }
    final uploaders = uploaderSet.toList()..sort();

    final searchField = SizedBox(
      height: 40,
      child: TextField(
        controller: _searchController,
        style: TextStyle(
          fontSize: 13,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
        decoration: InputDecoration(
          hintText: 'Search documents...',
          hintStyle: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
          ),
          prefixIcon: Icon(
            LucideIcons.search,
            size: 16,
            color: isDark ? Colors.white54 : const Color(0xFF64748B),
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 14),
                  onPressed: () {
                    _searchController.clear();
                    _applyFilters();
                  },
                )
              : null,
          filled: true,
          fillColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
              width: 1.0,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
              width: 1.0,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(22),
            borderSide: const BorderSide(
              color: AppColors.primary,
              width: 1.2,
            ),
          ),
        ),
        onSubmitted: (_) => _applyFilters(),
        onChanged: (val) {
          setState(() {});
          if (val.isEmpty) _applyFilters();
        },
      ),
    );

    final typeButton = _buildFilterButton(
      isDark: isDark,
      icon: LucideIcons.fileText,
      label: _selectedType == 'All' ? 'Type' : _selectedType,
      isFiltered: _selectedType != 'All',
      onSelected: (val) {
        setState(() => _selectedType = val);
        _applyFilters();
      },
      items: const ['All', 'PDF', 'Images', 'Other'],
    );

    final uploaderButton = _buildFilterButton(
      isDark: isDark,
      icon: LucideIcons.user,
      label: _selectedUploader ?? 'Uploaded By',
      isFiltered: _selectedUploader != null,
      onSelected: (val) {
        setState(() => _selectedUploader = val == 'All' ? null : val);
        _applyFilters();
      },
      items: ['All', ...uploaders],
    );

    final dateButton = _buildDateFilterButton(isDark);
    final refreshBtn = _buildRefreshButton(isDark);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 620;
        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              searchField,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: typeButton),
                  const SizedBox(width: 8),
                  Expanded(child: uploaderButton),
                  const SizedBox(width: 8),
                  Expanded(child: dateButton),
                  const SizedBox(width: 8),
                  refreshBtn,
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 10),
            typeButton,
            const SizedBox(width: 10),
            uploaderButton,
            const SizedBox(width: 10),
            dateButton,
            const SizedBox(width: 10),
            refreshBtn,
          ],
        );
      },
    );
  }

  Widget _buildFilterButton({
    required bool isDark,
    required IconData icon,
    required String label,
    required bool isFiltered,
    required ValueChanged<String> onSelected,
    required List<String> items,
  }) {
    final bgColor = isFiltered
        ? AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.08)
        : (isDark ? const Color(0xFF1E293B) : Colors.white);
    final borderColor = isFiltered
        ? AppColors.primary.withValues(alpha: 0.45)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFE2E8F0));

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<String>(
        tooltip: '',
        borderRadius: BorderRadius.circular(20),
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        elevation: 8,
        shape: apexPopupMenuShape(isDark),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        onSelected: onSelected,
        itemBuilder: (ctx) {
          return items.map((item) {
            final isSel = (item == 'All' && !isFiltered) || item == label;
            return PopupMenuItem<String>(
              value: item,
              padding: EdgeInsets.zero,
              height: 38,
              child: ApexMenuHoverTile(
                label: item == 'All' ? 'All' : item,
                isDark: isDark,
                isSelected: isSel,
                icon: icon,
              ),
            );
          }).toList();
        },
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          color: Colors.transparent,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: isFiltered
                    ? AppColors.primary
                    : (isDark ? Colors.white70 : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isFiltered ? FontWeight.w600 : FontWeight.w500,
                  color: isFiltered
                      ? AppColors.primary
                      : (isDark ? Colors.white : const Color(0xFF1E293B)),
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronDown,
                size: 14,
                color: isFiltered
                    ? AppColors.primary
                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateFilterButton(bool isDark) {
    const dateOptions = [
      'All Dates',
      'Today',
      'Yesterday',
      'Last 7 Days',
      'Last 30 Days',
      'This Month',
      'Previous Month',
      'Custom Range',
    ];

    final isFiltered = _selectedDatePreset != 'All Dates';
    final bgColor = isFiltered
        ? AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.08)
        : (isDark ? const Color(0xFF1E293B) : Colors.white);
    final borderColor = isFiltered
        ? AppColors.primary.withValues(alpha: 0.45)
        : (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : const Color(0xFFE2E8F0));

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<String>(
        tooltip: '',
        borderRadius: BorderRadius.circular(20),
        position: PopupMenuPosition.under,
        offset: const Offset(0, 6),
        elevation: 8,
        shape: apexPopupMenuShape(isDark),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        onSelected: (val) async {
          if (val == 'Custom Range') {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: _customDateRange ??
                  DateTimeRange(
                    start: DateTime.now().subtract(const Duration(days: 7)),
                    end: DateTime.now(),
                  ),
            );
            if (range != null) {
              setState(() {
                _customDateRange = range;
                _selectedDatePreset = 'Custom Range';
              });
              _applyFilters();
            }
          } else {
            setState(() {
              _selectedDatePreset = val;
              _customDateRange = null;
            });
            _applyFilters();
          }
        },
        itemBuilder: (ctx) {
          return dateOptions.map((opt) {
            final isSel = _selectedDatePreset == opt;
            return PopupMenuItem<String>(
              value: opt,
              padding: EdgeInsets.zero,
              height: 38,
              child: ApexMenuHoverTile(
                label: opt,
                isDark: isDark,
                isSelected: isSel,
                icon: opt == 'All Dates'
                    ? LucideIcons.calendarDays
                    : LucideIcons.calendar,
              ),
            );
          }).toList();
        },
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          color: Colors.transparent,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                LucideIcons.calendar,
                size: 15,
                color: isFiltered
                    ? AppColors.primary
                    : (isDark ? Colors.white70 : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 8),
              Text(
                _selectedDatePreset,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isFiltered ? FontWeight.w600 : FontWeight.w500,
                  color: isFiltered
                      ? AppColors.primary
                      : (isDark ? Colors.white : const Color(0xFF1E293B)),
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronDown,
                size: 14,
                color: isFiltered
                    ? AppColors.primary
                    : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRefreshButton(bool isDark) {
    return Tooltip(
      message: 'Refresh documents',
      child: Material(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => ref
              .read(projectDocumentListFamily(_projectIdStr).notifier)
              .refresh(),
          borderRadius: BorderRadius.circular(20),
          hoverColor: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFF1F5F9),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0),
                width: 1.0,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              LucideIcons.refreshCw,
              size: 15,
              color: isDark ? Colors.white70 : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentListArea(bool isDark, DocumentListState docState) {
    if (docState.isLoading && docState.documents.isEmpty) {
      return Column(
        children: List.generate(
          4,
          (i) => const PremiumSkeletonRow(),
        ),
      );
    }

    if (docState.errorMessage != null && docState.documents.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.alertCircle,
                  size: 36, color: AppColors.error),
              const SizedBox(height: 12),
              Text(
                'Failed to load documents',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                docState.errorMessage!,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: () => ref
                    .read(projectDocumentListFamily(_projectIdStr).notifier)
                    .refresh(),
                icon: const Icon(LucideIcons.refreshCw, size: 14),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (docState.documents.isEmpty) {
      return _buildEmptyState(isDark);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTable = constraints.maxWidth >= 680;
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
              width: 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isTable) _buildTableHeader(isDark),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docState.documents.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFFF1F5F9),
                ),
                itemBuilder: (ctx, index) {
                  final doc = docState.documents[index];
                  return _buildDocumentRow(isDark, doc, isTable);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTableHeader(bool isDark) {
    final headerStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
      color: isDark ? Colors.white54 : const Color(0xFF64748B),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : const Color(0xFFF1F5F9),
            width: 1.0,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text('NAME', style: headerStyle),
          ),
          SizedBox(
            width: 75,
            child: Text('TYPE', style: headerStyle),
          ),
          SizedBox(
            width: 85,
            child: Text('SIZE', style: headerStyle),
          ),
          SizedBox(
            width: 150,
            child: Text('UPLOADED BY', style: headerStyle),
          ),
          SizedBox(
            width: 120,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('DATE', style: headerStyle),
                const SizedBox(width: 4),
                Icon(
                  LucideIcons.arrowUpDown,
                  size: 12,
                  color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 85,
            child: Text(
              'ACTIONS',
              style: headerStyle,
              textAlign: TextAlign.right,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                LucideIcons.folderClosed,
                size: 38,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'No documents uploaded yet',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Upload requirements, designs, diagrams or notes to share with your team.',
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _showUploadDialog,
              icon: const Icon(LucideIcons.plus, size: 14),
              label: const Text('Upload Document'),
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? AppColors.primaryLight : AppColors.primary,
                backgroundColor: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
                side: BorderSide(
                  color: isDark
                      ? AppColors.primaryLight.withValues(alpha: 0.4)
                      : AppColors.primary.withValues(alpha: 0.45),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getInitials(String name) {
    if (name.trim().isEmpty) return 'U';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
  }

  (Color bg, Color text) _getAvatarColors(String name, bool isDark) {
    if (isDark) {
      return (
        AppColors.primary.withValues(alpha: 0.25),
        AppColors.primaryLight,
      );
    }
    final initials = _getInitials(name);
    if (initials == 'PK') {
      return (const Color(0xFFEDE9FE), const Color(0xFF7C3AED));
    }
    if (initials == 'RK') {
      return (const Color(0xFFDCFCE7), const Color(0xFF16A34A));
    }
    const palettes = [
      (Color(0xFFEDE9FE), Color(0xFF7C3AED)), // purple
      (Color(0xFFDCFCE7), Color(0xFF16A34A)), // green
      (Color(0xFFDBEAFE), Color(0xFF2563EB)), // blue
      (Color(0xFFFEF3C7), Color(0xFFD97706)), // amber
      (Color(0xFFFCE7F3), Color(0xFFDB2777)), // pink
      (Color(0xFFE0E7FF), Color(0xFF4F46E5)), // indigo
    ];
    final hash = name.codeUnits.fold(0, (prev, elem) => prev + elem);
    return palettes[hash % palettes.length];
  }

  Widget _buildFileThumbnail(ProjectDocumentModel doc, bool isDark) {
    final ext = doc.fileExtension.toLowerCase();
    Color bgColor;
    IconData iconData;

    if (doc.isPdf || ext == 'pdf') {
      bgColor = const Color(0xFFEF4444);
      iconData = LucideIcons.fileText;
    } else if (ext == 'zip' || ext == 'rar' || ext == 'tar' || ext == '7z') {
      bgColor = const Color(0xFF3B82F6);
      iconData = LucideIcons.fileArchive;
    } else if (doc.isImage) {
      bgColor = const Color(0xFF10B981);
      iconData = LucideIcons.image;
    } else if (ext == 'doc' || ext == 'docx') {
      bgColor = const Color(0xFF2563EB);
      iconData = LucideIcons.fileText;
    } else if (ext == 'xls' || ext == 'xlsx') {
      bgColor = const Color(0xFF059669);
      iconData = LucideIcons.fileSpreadsheet;
    } else {
      bgColor = const Color(0xFF6366F1);
      iconData = LucideIcons.file;
    }

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Icon(
        iconData,
        size: 18,
        color: Colors.white,
      ),
    );
  }

  Widget _buildTypeBadge(ProjectDocumentModel doc, bool isDark) {
    final ext = doc.fileExtension.toUpperCase();
    final extLower = doc.fileExtension.toLowerCase();

    Color bg;
    Color fg;

    if (extLower == 'pdf') {
      bg = isDark
          ? const Color(0xFF7F1D1D).withValues(alpha: 0.5)
          : const Color(0xFFFEE2E2);
      fg = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFEF4444);
    } else if (extLower == 'zip' || extLower == 'rar' || extLower == '7z') {
      bg = isDark
          ? const Color(0xFF4C1D95).withValues(alpha: 0.5)
          : const Color(0xFFEDE9FE);
      fg = isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6366F1);
    } else if (doc.isImage) {
      bg = isDark
          ? const Color(0xFF064E3B).withValues(alpha: 0.5)
          : const Color(0xFFDCFCE7);
      fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF16A34A);
    } else {
      bg = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : const Color(0xFFF1F5F9);
      fg = isDark ? Colors.white70 : const Color(0xFF475569);
    }

    final displayExt = ext.isNotEmpty ? ext : 'FILE';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        displayExt,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _buildDateColumn(ProjectDocumentModel doc, bool isDark) {
    final date = doc.createdAt;
    final dateStr =
        date != null ? DateFormat('dd MMM yyyy').format(date) : 'Recently';
    final timeStr = date != null ? DateFormat('hh:mm a').format(date) : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          dateStr,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : const Color(0xFF334155),
          ),
        ),
        if (timeStr.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            timeStr,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUploaderColumn(ProjectDocumentModel doc, bool isDark) {
    final name =
        doc.uploadedByName.isNotEmpty ? doc.uploadedByName : 'Team Member';
    final initials = _getInitials(name);
    final (bg, fg) = _getAvatarColors(name, isDark);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
          ),
          child: Text(
            initials,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white : const Color(0xFF334155),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildActionsMenu(
      ProjectDocumentModel doc, bool isDark, bool canModify) {
    final menuItems = <ApexMenuItem<String>>[
      const ApexMenuItem(
        value: 'preview',
        label: 'Preview',
        icon: LucideIcons.eye,
      ),
      const ApexMenuItem(
        value: 'download',
        label: 'Download',
        icon: LucideIcons.download,
      ),
      const ApexMenuItem(
        value: 'share',
        label: 'Share',
        icon: LucideIcons.share2,
      ),
      if (canModify) ...[
        const ApexMenuItem(
          value: 'edit',
          label: 'Edit',
          icon: LucideIcons.fileEdit,
        ),
        const ApexMenuItem(
          value: 'replace',
          label: 'Replace',
          icon: LucideIcons.refreshCw,
        ),
        const ApexMenuItem(
          value: 'delete',
          label: 'Delete',
          icon: LucideIcons.trash2,
          isDestructive: true,
        ),
      ],
    ];

    return ApexActionMenu<String>(
      items: menuItems,
      onSelected: (action) {
        switch (action) {
          case 'preview':
            _previewDocument(doc);
            break;
          case 'download':
            _downloadDocument(doc);
            break;
          case 'share':
            _shareDocument(doc);
            break;
          case 'edit':
            _editDocument(doc);
            break;
          case 'replace':
            _replaceDocument(doc);
            break;
          case 'delete':
            _deleteDocument(doc);
            break;
        }
      },
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          LucideIcons.ellipsisVertical,
          size: 16,
          color: isDark ? Colors.white54 : const Color(0xFF64748B),
        ),
      ),
    );
  }

  Widget _buildDocumentRow(
      bool isDark, ProjectDocumentModel doc, bool isTable) {
    final canModify = _canModifyDoc(doc);
    final subtitle = doc.originalFilename.isNotEmpty && doc.originalFilename != doc.title
        ? doc.originalFilename
        : '${doc.documentTypeName} document';

    if (!isTable) {
      return InkWell(
        onTap: () => _showDetailsDialog(doc),
        hoverColor: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : const Color(0xFFF8FAFC),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildFileThumbnail(doc, isDark),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.title.isNotEmpty
                              ? doc.title
                              : doc.originalFilename,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white54
                                : const Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _buildActionsMenu(doc, isDark, canModify),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildTypeBadge(doc, isDark),
                  const SizedBox(width: 8),
                  Text(
                    doc.fileSizeFormatted,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark
                          ? Colors.white54
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const Spacer(),
                  _buildUploaderColumn(doc, isDark),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => _showDetailsDialog(doc),
      hoverColor: isDark
          ? Colors.white.withValues(alpha: 0.03)
          : const Color(0xFFF8FAFC),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // 1. NAME
            Expanded(
              child: Row(
                children: [
                  _buildFileThumbnail(doc, isDark),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          doc.title.isNotEmpty
                              ? doc.title
                              : doc.originalFilename,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? Colors.white54
                                : const Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),

            // 2. TYPE
            SizedBox(
              width: 75,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _buildTypeBadge(doc, isDark),
              ),
            ),

            // 3. SIZE
            SizedBox(
              width: 85,
              child: Text(
                doc.fileSizeFormatted,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark
                      ? Colors.white70
                      : const Color(0xFF64748B),
                ),
              ),
            ),

            // 4. UPLOADED BY
            SizedBox(
              width: 150,
              child: _buildUploaderColumn(doc, isDark),
            ),

            // 5. DATE
            SizedBox(
              width: 120,
              child: _buildDateColumn(doc, isDark),
            ),

            // 6. ACTIONS
            SizedBox(
              width: 85,
              child: Align(
                alignment: Alignment.centerRight,
                child: _buildActionsMenu(doc, isDark, canModify),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Upload Document Dialog ───────────────────────────────────────────────────

class _UploadDocumentDialog extends ConsumerStatefulWidget {
  final int projectId;
  final String projectName;

  const _UploadDocumentDialog({
    required this.projectId,
    required this.projectName,
  });

  @override
  ConsumerState<_UploadDocumentDialog> createState() =>
      _UploadDocumentDialogState();
}

class _UploadDocumentDialogState extends ConsumerState<_UploadDocumentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  PlatformFile? _pickedFile;
  int? _pickedFileSize;
  bool _isUploading = false;
  String? _uploadError;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'jpg',
          'jpeg',
          'png',
          'webp',
          'tiff',
          'bmp',
        ],
      );
      if (res.isNotEmpty) {
        final f = res.first;
        final len = await f.length();
        setState(() {
          _pickedFile = f;
          _pickedFileSize = len;
          if (_titleController.text.trim().isEmpty) {
            final name = f.name;
            final dotIdx = name.lastIndexOf('.');
            _titleController.text =
                dotIdx > 0 ? name.substring(0, dotIdx) : name;
          }
          _uploadError = null;
        });
      }
    } catch (e) {
      setState(() => _uploadError = 'Could not pick file: $e');
    }
  }

  Future<void> _submit() async {
    if (_pickedFile == null) {
      setState(() => _uploadError = 'Please select a file to upload');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isUploading = true;
      _uploadError = null;
    });

    try {
      final bytes = await _pickedFile!.readAsBytes();

      final doc = await DocumentService().uploadDocument(
        fileBytes: bytes,
        filename: _pickedFile!.name,
        title: _titleController.text.trim(),
        projectId: widget.projectId,
      );

      if (doc != null) {
        if (mounted) Navigator.pop(context, true);
      } else {
        throw Exception('Server rejected the upload. Please verify authorization.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploading = false;
          _uploadError = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Upload Project Document',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.pop(context, false),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.projectName,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 18),

                // File picker box
                InkWell(
                  onTap: _isUploading ? null : _pickFile,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        vertical: 20, horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.03)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _pickedFile != null
                            ? AppColors.primary
                            : (isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : const Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          _pickedFile != null
                              ? LucideIcons.fileCheck
                              : LucideIcons.uploadCloud,
                          size: 32,
                          color: _pickedFile != null
                              ? AppColors.primary
                              : (isDark
                                  ? Colors.white54
                                  : const Color(0xFF94A3B8)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _pickedFile != null
                              ? _pickedFile!.name
                              : 'Click to select PDF or image',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _pickedFile != null
                              ? '${((_pickedFileSize ?? 0) / (1024 * 1024)).toStringAsFixed(2)} MB'
                              : 'Supported: PDF, JPG, PNG, WEBP, TIFF (Max 25MB)',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? Colors.white38
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Title field
                Text(
                  'Document Title',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _titleController,
                  enabled: !_isUploading,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. Project Architecture Specs',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Title is required' : null,
                ),
                const SizedBox(height: 14),

                // Optional notes/description
                Text(
                  'Description (Optional)',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : const Color(0xFF334155),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descController,
                  enabled: !_isUploading,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Add context or notes...',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                ),

                if (_uploadError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _uploadError!,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.error),
                  ),
                ],

                const SizedBox(height: 20),

                // Actions
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed:
                          _isUploading ? null : () => Navigator.pop(context, false),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _isUploading ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _isUploading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Upload',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Document In-App Preview Dialog ───────────────────────────────────────────

class _DocumentPreviewDialog extends StatefulWidget {
  final ProjectDocumentModel doc;

  const _DocumentPreviewDialog({required this.doc});

  @override
  State<_DocumentPreviewDialog> createState() => _DocumentPreviewDialogState();
}

class _DocumentPreviewDialogState extends State<_DocumentPreviewDialog> {
  int _currentPage = 0;
  int _pageCount = 1;
  bool _isLoading = true;
  String? _error;
  Uint8List? _previewBytes;
  final TransformationController _transformController =
      TransformationController();

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Future<void> _loadPage() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final isPdf = widget.doc.isPdf;

      if (isPdf) {
        final total =
            await DocumentService().getDocumentPageCount(widget.doc.id);
        if (mounted) {
          setState(() {
            _pageCount = total > 0 ? total : 1;
          });
        }
        final bytes = await DocumentService()
            .downloadDocumentPreviewBytes(widget.doc.id, page: _currentPage);
        if (mounted) {
          setState(() {
            _previewBytes = bytes;
            _isLoading = false;
            if (bytes == null || bytes.isEmpty) {
              _error = 'Preview not available for this page';
            }
          });
        }
      } else if (widget.doc.isImage) {
        final bytes =
            await DocumentService().downloadDocumentBytes(widget.doc.id);
        if (mounted) {
          setState(() {
            _previewBytes = bytes;
            _isLoading = false;
            if (bytes == null || bytes.isEmpty) {
              _error = 'Preview not available for this image';
            }
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _error = 'Preview unavailable for this file format';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Failed to load preview: $e';
        });
      }
    }
  }

  void _zoomIn() {
    _transformController.value =
        _transformController.value.clone()..scaleByDouble(1.25, 1.25, 1.0, 1.0);
  }

  void _zoomOut() {
    _transformController.value =
        _transformController.value.clone()..scaleByDouble(0.8, 0.8, 1.0, 1.0);
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ext = widget.doc.fileExtension.toUpperCase();
    final isPdf = widget.doc.isPdf;

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 720),
        child: Column(
          children: [
            // Top Toolbar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isPdf ? LucideIcons.fileText : LucideIcons.image,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.doc.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '$ext · ${widget.doc.fileSizeFormatted}',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark
                                ? Colors.white54
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // PDF Page navigation
                  if (isPdf && _pageCount > 1) ...[
                    IconButton(
                      icon: const Icon(LucideIcons.chevronLeft, size: 16),
                      onPressed: _currentPage > 0 && !_isLoading
                          ? () {
                              setState(() => _currentPage--);
                              _loadPage();
                            }
                          : null,
                    ),
                    Text(
                      'Page ${_currentPage + 1} of $_pageCount',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color:
                            isDark ? Colors.white70 : const Color(0xFF475569),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.chevronRight, size: 16),
                      onPressed: _currentPage < _pageCount - 1 && !_isLoading
                          ? () {
                              setState(() => _currentPage++);
                              _loadPage();
                            }
                          : null,
                    ),
                    const SizedBox(width: 8),
                  ],

                  // Zoom Controls
                  IconButton(
                    tooltip: 'Zoom In',
                    icon: const Icon(LucideIcons.zoomIn, size: 16),
                    onPressed: _zoomIn,
                  ),
                  IconButton(
                    tooltip: 'Zoom Out',
                    icon: const Icon(LucideIcons.zoomOut, size: 16),
                    onPressed: _zoomOut,
                  ),
                  IconButton(
                    tooltip: 'Reset Zoom',
                    icon: const Icon(LucideIcons.maximize2, size: 15),
                    onPressed: _resetZoom,
                  ),
                  const SizedBox(width: 8),

                  // Close button
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Main Preview Area
            Expanded(
              child: Container(
                color: isDark
                    ? const Color(0xFF020617)
                    : const Color(0xFFF8FAFC),
                child: Center(
                  child: _isLoading
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.primary,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Rendering preview...',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        )
                      : (_error != null
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.fileWarning,
                                  size: 40,
                                  color: isDark
                                      ? Colors.white38
                                      : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Preview unavailable',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _error!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white54
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            )
                          : (_previewBytes != null
                              ? InteractiveViewer(
                                  transformationController:
                                      _transformController,
                                  minScale: 0.5,
                                  maxScale: 4.0,
                                  child: Image.memory(
                                    _previewBytes!,
                                    fit: BoxFit.contain,
                                  ),
                                )
                              : const SizedBox.shrink())),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Document Details Dialog ──────────────────────────────────────────────────

class _DocumentDetailsDialog extends StatelessWidget {
  final ProjectDocumentModel doc;
  final bool canModify;
  final VoidCallback onPreview;
  final VoidCallback onDownload;
  final VoidCallback onEdit;
  final VoidCallback onReplace;
  final VoidCallback onDelete;

  const _DocumentDetailsDialog({
    required this.doc,
    required this.canModify,
    required this.onPreview,
    required this.onDownload,
    required this.onEdit,
    required this.onReplace,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateStr = doc.createdAt != null
        ? DateFormat('dd MMM yyyy, hh:mm a').format(doc.createdAt!)
        : 'N/A';

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Document Details',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              _detailRow('File Name', doc.originalFilename.isNotEmpty ? doc.originalFilename : doc.title, isDark),
              _detailRow('Title', doc.title, isDark),
              _detailRow('Category', doc.documentTypeName, isDark),
              _detailRow('Type', doc.fileExtension.toUpperCase(), isDark),
              _detailRow('Size', doc.fileSizeFormatted, isDark),
              _detailRow('Uploaded By', doc.uploadedByName.isNotEmpty ? doc.uploadedByName : 'Team Member', isDark),
              _detailRow('Uploaded Date', dateStr, isDark),
              _detailRow('Status', doc.status.toUpperCase(), isDark),

              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onPreview();
                    },
                    icon: const Icon(LucideIcons.eye, size: 14),
                    label: const Text('Preview'),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      onDownload();
                    },
                    icon: const Icon(LucideIcons.download, size: 14),
                    label: const Text('Download'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white54 : const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Edit Document Dialog ─────────────────────────────────────────────────────

class _EditDocumentDialog extends StatefulWidget {
  final ProjectDocumentModel doc;

  const _EditDocumentDialog({required this.doc});

  @override
  State<_EditDocumentDialog> createState() => _EditDocumentDialogState();
}

class _EditDocumentDialogState extends State<_EditDocumentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.doc.title);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final updated = await DocumentService().updateDocumentData(
        docId: widget.doc.id,
        title: _titleController.text.trim(),
        extractedData: {'title': _titleController.text.trim()},
      );
      if (updated != null) {
        if (mounted) Navigator.pop(context, true);
      } else {
        throw Exception('Failed to update document metadata');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Edit Document Title',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 14),

                TextFormField(
                  controller: _titleController,
                  enabled: !_isSaving,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  decoration: InputDecoration(
                    labelText: 'Document Title',
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Title is required'
                      : null,
                ),

                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!,
                      style:
                          const TextStyle(fontSize: 12, color: AppColors.error)),
                ],

                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.pop(context, false),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Changes'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Replace Document Dialog ──────────────────────────────────────────────────

class _ReplaceDocumentDialog extends StatefulWidget {
  final ProjectDocumentModel doc;

  const _ReplaceDocumentDialog({required this.doc});

  @override
  State<_ReplaceDocumentDialog> createState() => _ReplaceDocumentDialogState();
}

class _ReplaceDocumentDialogState extends State<_ReplaceDocumentDialog> {
  PlatformFile? _pickedFile;
  bool _isReplacing = false;
  String? _error;

  Future<void> _pickFile() async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'jpg',
          'jpeg',
          'png',
          'webp',
          'tiff',
          'bmp',
        ],
      );
      if (res.isNotEmpty) {
        setState(() {
          _pickedFile = res.first;
          _error = null;
        });
      }
    } catch (e) {
      setState(() => _error = 'Could not pick file: $e');
    }
  }

  Future<void> _submit() async {
    if (_pickedFile == null) {
      setState(() => _error = 'Please select a replacement file');
      return;
    }

    setState(() {
      _isReplacing = true;
      _error = null;
    });

    try {
      final bytes = await _pickedFile!.readAsBytes();

      final doc = await DocumentService().replaceDocument(
        docId: widget.doc.id,
        fileBytes: bytes,
        filename: _pickedFile!.name,
      );

      if (doc != null) {
        if (mounted) Navigator.pop(context, true);
      } else {
        throw Exception('Server rejected file replacement');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isReplacing = false;
          _error = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFFE2E8F0),
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Replace Document File',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This will replace the physical file for "${widget.doc.title}" while retaining the existing document metadata and history.',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),

              InkWell(
                onTap: _isReplacing ? null : _pickFile,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _pickedFile != null
                          ? AppColors.primary
                          : (isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : const Color(0xFFE2E8F0)),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        _pickedFile != null
                            ? LucideIcons.fileCheck
                            : LucideIcons.refreshCw,
                        size: 28,
                        color: _pickedFile != null
                            ? AppColors.primary
                            : (isDark
                                ? Colors.white54
                                : const Color(0xFF94A3B8)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _pickedFile != null
                            ? _pickedFile!.name
                            : 'Select new file',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.error)),
              ],

              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isReplacing
                        ? null
                        : () => Navigator.pop(context, false),
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color:
                            isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isReplacing ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: _isReplacing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Confirm Replace'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
