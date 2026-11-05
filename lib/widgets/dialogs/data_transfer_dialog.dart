import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../services/document_transfer_service.dart';

class DataTransferDialog extends StatefulWidget {
  final VoidCallback? onImportCompleted;

  const DataTransferDialog({super.key, this.onImportCompleted});

  static Future<void> show(BuildContext context, {VoidCallback? onImportCompleted}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (context) => DataTransferDialog(onImportCompleted: onImportCompleted),
    );
  }

  @override
  State<DataTransferDialog> createState() => _DataTransferDialogState();
}

class _DataTransferDialogState extends State<DataTransferDialog> {
  bool _isLoading = false;
  String _statusMessage = '';

  Future<void> _handleExport() async {
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final defaultName = 'ApexDesk_DocumentData_$dateStr.apexdata';

      final result = await FilePicker.saveFile(
        dialogTitle: 'Save ApexData Export Package',
        fileName: defaultName,
        bytes: Uint8List(0),
        allowedExtensions: ['apexdata'],
        type: FileType.custom,
      );

      final savePath = result != null
          ? (result.hasScheme && result.scheme == 'file'
              ? result.toFilePath()
              : result.path)
          : null;

      if (savePath == null || savePath.isEmpty) return;

      setState(() {
        _isLoading = true;
        _statusMessage = 'Packaging documents and files...';
      });

      final success = await DocumentTransferService.instance.exportData(savePath: savePath);

      setState(() {
        _isLoading = false;
      });

      if (mounted) {
        if (success) {
          _showInfoAlert(
            title: 'Export Successful',
            message: 'Document Section data package saved successfully at:\n\n$savePath',
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF16A34A),
          );
        } else {
          _showInfoAlert(
            title: 'Export Failed',
            message: 'Failed to create export package. Please check server logs.',
            icon: Icons.error_rounded,
            color: const Color(0xFFDC2626),
          );
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        _showInfoAlert(
          title: 'Export Error',
          message: 'An error occurred during export: $e',
          icon: Icons.error_rounded,
          color: const Color(0xFFDC2626),
        );
      }
    }
  }

  Future<void> _handleImport() async {
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: 'Select ApexData Package to Import',
        type: FileType.custom,
        allowedExtensions: ['apexdata', 'zip'],
      );

      if (result.isEmpty || result.first.path == null) return;

      final filePath = result.first.path!;

      setState(() {
        _isLoading = true;
        _statusMessage = 'Validating data package...';
      });

      final valResult = await DocumentTransferService.instance.validateImport(filePath);

      setState(() {
        _isLoading = false;
      });

      if (!mounted) return;

      if (!valResult.isValid) {
        _showInfoAlert(
          title: 'Invalid Package',
          message: valResult.errorMessage,
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFDC2626),
        );
        return;
      }

      // Show Validation Preview Dialog
      final confirm = await _showImportPreviewModal(valResult);
      if (confirm == true && mounted) {
        setState(() {
          _isLoading = true;
          _statusMessage = 'Merging documents and copying files...';
        });

        final execResult = await DocumentTransferService.instance.executeImport(valResult.sessionToken);

        setState(() {
          _isLoading = false;
        });

        if (mounted) {
          if (execResult.success) {
            await _showImportResultModal(execResult);
            if (widget.onImportCompleted != null) {
              widget.onImportCompleted!();
            }
          } else {
            _showInfoAlert(
              title: 'Import Failed',
              message: execResult.errorMessage,
              icon: Icons.error_rounded,
              color: const Color(0xFFDC2626),
            );
          }
        }
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        _showInfoAlert(
          title: 'Import Error',
          message: 'An error occurred during import: $e',
          icon: Icons.error_rounded,
          color: const Color(0xFFDC2626),
        );
      }
    }
  }

  Future<bool?> _showImportPreviewModal(ImportValidationResult val) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.analytics_rounded, color: Color(0xFF1D6FDC), size: 24),
            const SizedBox(width: 10),
            Text(
              'Import Preview Stats',
              style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
            ),
          ],
        ),
        content: Container(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildStatRow('Total Documents in Package', '${val.totalDocuments}', Icons.folder_zip_rounded, const Color(0xFF1D6FDC)),
              const Divider(height: 16),
              _buildStatRow('Physical Files Included', '${val.totalFiles}', Icons.insert_drive_file_rounded, const Color(0xFF475569)),
              const Divider(height: 16),
              _buildStatRow('New Documents (To Insert)', '${val.newCount}', Icons.add_circle_outline_rounded, const Color(0xFF16A34A)),
              const Divider(height: 16),
              _buildStatRow('Already Exists (Will Skip)', '${val.existingCount}', Icons.check_circle_outline_rounded, const Color(0xFF64748B)),
              const Divider(height: 16),
              _buildStatRow('Conflicts (Skipped Safely)', '${val.conflictCount}', Icons.warning_amber_rounded, const Color(0xFFEAB308)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.security_rounded, size: 16, color: Color(0xFF475569)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Existing documents will NOT be overwritten. An automatic database backup will be created.',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF475569)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF475569),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text('Cancel', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF0F172A),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: Text('Confirm & Import Data', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportResultModal(ImportExecutionResult res) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 24),
            const SizedBox(width: 10),
            Text(
              'Import Complete',
              style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatRow('Documents Imported', '${res.importedCount}', Icons.done_all_rounded, const Color(0xFF16A34A)),
            const SizedBox(height: 8),
            _buildStatRow('Files Copied', '${res.filesCopiedCount}', Icons.file_copy_rounded, const Color(0xFF1D6FDC)),
            const SizedBox(height: 8),
            _buildStatRow('Skipped (Duplicates)', '${res.skippedCount}', Icons.block_rounded, const Color(0xFF64748B)),
            const SizedBox(height: 16),
            if (res.backupPath.isNotEmpty) ...[
              Text(
                'Pre-Import DB Backup:',
                style: GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.bold, color: const Color(0xFF64748B)),
              ),
              const SizedBox(height: 4),
              SelectableText(
                res.backupPath,
                style: GoogleFonts.jetBrainsMono(fontSize: 11, color: const Color(0xFF0F172A)),
              ),
            ],
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF0F172A),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text('Done', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildStatRow(String label, String value, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569), fontWeight: FontWeight.w500),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  void _showInfoAlert({required String title, required String message, required IconData icon, required Color color}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 10),
            Text(title, style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
          ],
        ),
        content: Text(message, style: GoogleFonts.inter(fontSize: 14, color: const Color(0xFF475569))),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: const Color(0xFF0F172A),
              side: const BorderSide(color: Color(0xFF475569), width: 1.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text('OK', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 12,
      backgroundColor: Colors.white,
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title Header
            Row(
              children: [
                const Icon(Icons.swap_horizontal_circle_rounded, color: Color(0xFF1D6FDC), size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bidirectional Data Transfer (.apexdata)',
                        style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A)),
                      ),
                      Text(
                        'Export and import documents cleanly between PCs (PC 1 ↔ PC 2)',
                        style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            if (_isLoading) ...[
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(color: Color(0xFF1D6FDC)),
                      const SizedBox(height: 16),
                      Text(_statusMessage, style: GoogleFonts.inter(fontSize: 13, color: const Color(0xFF475569))),
                    ],
                  ),
                ),
              ),
            ] else ...[
              // Action Card 1: EXPORT
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      alignment: Alignment.center,
                      child: const Icon(Icons.unarchive_rounded, color: Color(0xFF0284C7), size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Export Data Package', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                          const SizedBox(height: 2),
                          Text('Package documents, extractions, ledgers & files into .apexdata file.', style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _handleExport,
                      icon: const Icon(Icons.upload_rounded, size: 16, color: Color(0xFF0F172A)),
                      label: Text('Export', style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Color(0xFF475569), width: 1.0),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Action Card 2: IMPORT
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      alignment: Alignment.center,
                      child: const Icon(Icons.archive_rounded, color: Color(0xFF16A34A), size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Import Data Package', style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                          const SizedBox(height: 2),
                          Text('Safely merge documents from another PC with pre-import preview.', style: GoogleFonts.inter(fontSize: 12, color: const Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _handleImport,
                      icon: const Icon(Icons.download_rounded, size: 16, color: Color(0xFF0F172A)),
                      label: Text('Import', style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: const Color(0xFF0F172A))),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: const BorderSide(color: Color(0xFF475569), width: 1.0),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Close Button
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: const Color(0xFF475569),
                  side: const BorderSide(color: Color(0xFF475569), width: 1.0),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                ),
                child: Text('Close', style: GoogleFonts.inter(fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
