import 'dart:typed_data';
import '../../utils/firebase_stub.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:project_office/widgets/premium/toast_service.dart';
import 'package:project_office/widgets/premium/premium_skeleton.dart';
import 'package:project_office/widgets/premium/premium_empty_state.dart';
import 'package:project_office/widgets/premium/premium_error_state.dart';
import '../../theme/app_colors.dart';
import 'package:project_office/utils/workspace_utils.dart';

class ProjectDocumentsScreen extends StatefulWidget {
  final String projectId;
  final String projectName;

  const ProjectDocumentsScreen({
    super.key,
    required this.projectId,
    required this.projectName,
  });

  @override
  State<ProjectDocumentsScreen> createState() => _ProjectDocumentsScreenState();
}

class _ProjectDocumentsScreenState extends State<ProjectDocumentsScreen> {
  void _showUploadSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UploadBottomSheet(projectId: widget.projectId),
    );
  }

  Future<void> _deleteDocument(String docId, String fileUrl) async {
    final confirm = await showWorkspaceDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Document'),
        content: const Text('Are you sure you want to delete this document?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        if (fileUrl.isNotEmpty && fileUrl.contains('firebase')) {
          try {
            await FirebaseStorage.instance.refFromURL(fileUrl).delete();
          } catch (_) {}
        }
        await FirebaseFirestore.instance
            .collection('project_documents')
            .doc(docId)
            .delete();
        if (mounted) {
          ToastService.show(
            context,
            message: 'Document Deleted: The document has been successfully removed.',
            type: ToastType.success,
          );
        }
      } catch (e) {
        if (mounted) {
          ToastService.show(
            context,
            message: 'Error deleting document: ${e.toString()}',
            type: ToastType.error,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : AppColors.backgroundLight,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.surfaceDark : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft),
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
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              onPressed: _showUploadSheet,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add Document'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('project_documents')
            .where('projectId', isEqualTo: widget.projectId)
            .orderBy('uploadedAt', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return ListView.builder(
              padding: const EdgeInsets.all(24.0),
              itemCount: 4,
              itemBuilder: (context, index) => const PremiumSkeletonRow(),
            );
          }

          if (snapshot.hasError) {
            return PremiumErrorState(
              title: 'Failed to load documents',
              message: snapshot.error.toString(),
            );
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return const PremiumEmptyState(
              icon: LucideIcons.folder,
              title: "No documents yet",
              subtitle: "Upload a document to get started.",
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(24),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (ctx, i) {
              final doc = docs[i];
              final data = doc.data();
              return _DocumentTile(
                docId: doc.id,
                data: data,
                isDark: isDark,
                onDelete: () => _deleteDocument(doc.id, data['fileUrl'] ?? ''),
              );
            },
          );
        },
      ),
    );
  }


}

// ─── Document Tile ───────────────────────────────────────────────────────────

class _DocumentTile extends StatelessWidget {
  final String docId;
  final Map<String, dynamic> data;
  final bool isDark;
  final VoidCallback onDelete;

  const _DocumentTile({
    required this.docId,
    required this.data,
    required this.isDark,
    required this.onDelete,
  });

  IconData _fileIcon(String ext) {
    if (ext.contains('pdf')) return LucideIcons.fileText;
    if (ext.contains('png') || ext.contains('jpg') || ext.contains('jpeg')) {
      return LucideIcons.image;
    }
    if (ext.contains('doc') || ext.contains('docx')) {
      return LucideIcons.fileType;
    }
    if (ext.contains('xls') || ext.contains('xlsx')) return LucideIcons.sheet;
    return LucideIcons.file;
  }

  Color _fileColor(String ext) {
    if (ext.contains('pdf')) return Colors.red;
    if (ext.contains('png') || ext.contains('jpg') || ext.contains('jpeg')) {
      return Colors.blue;
    }
    if (ext.contains('doc') || ext.contains('docx')) return Colors.blueAccent;
    if (ext.contains('xls') || ext.contains('xlsx')) return Colors.green;
    return Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final ext = (data['fileType'] ?? '').toString().toLowerCase();
    final uploadedAt = data['uploadedAt'] as Timestamp?;
    final dateStr = uploadedAt != null
        ? DateFormat('d MMM yyyy, hh:mm a').format(uploadedAt.toDate())
        : 'N/A';
    final fileUrl = data['fileUrl'] as String? ?? '';
    final iconColor = _fileColor(ext);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(_fileIcon(ext), color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data['title'] ?? 'Untitled Document',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.textPrimaryLight,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.user,
                        size: 11,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          data['uploadedBy'] ?? 'User',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        LucideIcons.clock,
                        size: 11,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        dateStr,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ActionBtn(
                  icon: LucideIcons.eye,
                  color: AppColors.primary,
                  tooltip: 'View Document',
                  onTap: () async {
                    if (fileUrl.isNotEmpty) {
                      final uri = Uri.parse(fileUrl);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    }
                  },
                ),
                const SizedBox(width: 6),
                _ActionBtn(
                  icon: LucideIcons.download,
                  color: AppColors.info,
                  tooltip: 'Download Document',
                  onTap: () async {
                    if (fileUrl.isNotEmpty) {
                      final uri = Uri.parse(fileUrl);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      }
                    }
                  },
                ),
                const SizedBox(width: 6),
                _ActionBtn(
                  icon: LucideIcons.trash2,
                  color: AppColors.error,
                  tooltip: 'Delete Document',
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

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }
}

// ─── Upload Bottom Sheet ──────────────────────────────────────────────────────

class _UploadBottomSheet extends StatefulWidget {
  final String projectId;

  const _UploadBottomSheet({required this.projectId});

  @override
  State<_UploadBottomSheet> createState() => _UploadBottomSheetState();
}

class _UploadBottomSheetState extends State<_UploadBottomSheet> {
  final _titleController = TextEditingController();
  PlatformFile? _selectedFile;
  bool _isUploading = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    // FilePicker.platform.pickFiles ki jagah FilePicker.pickFiles use karein:
    final result = await FilePicker.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'docx', 'xlsx'],
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() => _selectedFile = result.files.first);
    }
  }

  Future<void> _upload() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ToastService.show(
        context,
        message: 'Validation Error: Please enter a document title.',
        type: ToastType.info,
      );
      return;
    }
    if (_selectedFile == null) {
      ToastService.show(
        context,
        message: 'Validation Error: Please select a file to upload.',
        type: ToastType.info,
      );
      return;
    }

    final Uint8List? bytes = _selectedFile!.bytes;
    if (bytes == null) {
      ToastService.show(
        context,
        message: 'Error: Failed to read file contents.',
        type: ToastType.error,
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      final uploaderName = user.displayName ?? user.email ?? 'User';
      final uploaderId = user.uid;

      final ts = DateTime.now().millisecondsSinceEpoch;
      // Clean filename to remove invalid special characters
      final safeFileName = _selectedFile!.name.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );

      final storageRef = FirebaseStorage.instance.ref().child(
        'project_documents/${widget.projectId}/${ts}_$safeFileName',
      );

      final ext = _selectedFile!.extension?.toLowerCase() ?? '';
      String contentType = 'application/octet-stream';
      if (ext == 'pdf') {
        contentType = 'application/pdf';
      } else if (['png', 'jpg', 'jpeg'].contains(ext)) {
        contentType = 'image/$ext';
      }

      // 1. Upload file using putData
      final uploadTask = storageRef.putData(
        bytes,
        SettableMetadata(contentType: contentType),
      );

      // 2. Properly await the upload task completion
      await uploadTask.whenComplete(() {});

      // 3. Get the download URL directly from storageRef
      final downloadUrl = await storageRef.getDownloadURL();

      String sizeStr = '${(bytes.length / 1024).toStringAsFixed(1)} KB';
      if (bytes.length > 1024 * 1024) {
        sizeStr = '${(bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB';
      }

      // 4. Save metadata to Firestore
      await FirebaseFirestore.instance.collection('project_documents').add({
        'projectId': widget.projectId,
        'title': title,
        'fileUrl': downloadUrl,
        'fileType': ext,
        'size': sizeStr,
        'uploadedBy': uploaderName,
        'uploadedById': uploaderId,
        'uploadedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        Navigator.pop(context);
        ToastService.show(
          context,
          message: 'Upload Successful: Document uploaded successfully.',
          type: ToastType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        ToastService.show(
          context,
          message: 'Upload Failed: ${e.toString()}',
          type: ToastType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottomPad),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  LucideIcons.uploadCloud,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Upload Document',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.textPrimaryLight,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              labelText: 'Document Title',
              prefixIcon: const Icon(LucideIcons.fileText, size: 18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: _pickFile,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                border: Border.all(
                  color: _selectedFile != null
                      ? AppColors.primary
                      : Colors.grey.withValues(alpha: 0.3),
                  width: _selectedFile != null ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(12),
                color: _selectedFile != null
                    ? AppColors.primary.withValues(alpha: 0.04)
                    : Colors.transparent,
              ),
              child: Column(
                children: [
                  Icon(
                    _selectedFile != null
                        ? LucideIcons.checkCircle
                        : LucideIcons.fileUp,
                    size: 36,
                    color: _selectedFile != null
                        ? AppColors.primary
                        : Colors.grey,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _selectedFile != null
                        ? '📄 ${_selectedFile!.name}'
                        : 'Tap to select file',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _selectedFile != null
                          ? AppColors.primary
                          : Colors.grey,
                      fontWeight: _selectedFile != null
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  if (_selectedFile == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'PDF, PNG, JPG, DOCX, XLSX supported',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade400,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isUploading ? null : _upload,
              icon: _isUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.uploadCloud, size: 18),
              label: Text(_isUploading ? 'Uploading...' : 'Upload Document'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
