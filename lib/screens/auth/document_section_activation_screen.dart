import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../providers/license_provider.dart';
import '../../services/machine_id_service.dart';

class DocumentSectionActivationScreen extends ConsumerStatefulWidget {
  final VoidCallback? onActivationSuccess;

  const DocumentSectionActivationScreen({
    super.key,
    this.onActivationSuccess,
  });

  @override
  ConsumerState<DocumentSectionActivationScreen> createState() =>
      _DocumentSectionActivationScreenState();
}

class _DocumentSectionActivationScreenState
    extends ConsumerState<DocumentSectionActivationScreen> {
  final _keyController = TextEditingController();

  String _machineId = "Loading...";
  bool _isCopied = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadMachineId();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadMachineId() async {
    final id = await MachineIdService.instance.getMachineId();
    if (mounted) {
      setState(() {
        _machineId = id;
      });
    }
  }

  Future<void> _copyMachineId() async {
    await MachineIdService.instance.copyToClipboard(_machineId);
    setState(() {
      _isCopied = true;
    });
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _isCopied = false;
        });
      }
    });
  }

  Future<void> _handleActivate() async {
    final rawKey = _keyController.text.trim();
    if (rawKey.isEmpty) {
      setState(() {
        _errorMessage = "Please enter or paste a license key.";
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final result = await ref
        .read(licenseProvider.notifier)
        .activateKey(rawKey);

    if (mounted) {
      setState(() {
        _isSubmitting = false;
      });

      if (result.isValid) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("License activated successfully!"),
            backgroundColor: Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 3),
          ),
        );
        if (widget.onActivationSuccess != null) {
          widget.onActivationSuccess!();
        }
      } else {
        setState(() {
          _errorMessage = result.errorMessage;
        });
      }
    }
  }

  Future<void> _handleImportFile() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['apexlic', 'lic', 'txt'],
      );

      if (result.isNotEmpty && result.first.path != null) {
        final file = File(result.first.path!);
        final content = await file.readAsString();
        _keyController.text = content.trim();
        _handleActivate();
      }
    } catch (e) {
      setState(() {
        _errorMessage = "Failed to read license file: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEBF3FA),
      body: Stack(
        children: [
          // Background Gradient
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFE2EDF7),
                    Color(0xFFEFF5FA),
                    Color(0xFFF6FAFE),
                  ],
                ),
              ),
            ),
          ),

          // Header Bar Mockup (ApexDesk – Joshi Scale)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 38,
            child: Container(
              color: Colors.white.withValues(alpha: 0.7),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Center(
                      child: Text(
                        'A',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'ApexDesk – Joshi Scale',
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: const [
                      Icon(Icons.remove, size: 16, color: Color(0xFF64748B)),
                      SizedBox(width: 16),
                      Icon(Icons.crop_square, size: 14, color: Color(0xFF64748B)),
                      SizedBox(width: 16),
                      Icon(Icons.close, size: 16, color: Color(0xFF64748B)),
                    ],
                  )
                ],
              ),
            ),
          ),

          // Centered Activation Card
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: 520,
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 36,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 30,
                      spreadRadius: 4,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Shield Icon
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF3B82F6).withValues(alpha: 0.3),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.verified_user_rounded,
                        size: 36,
                        color: Color(0xFF1D6FDC),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Title
                    Text(
                      'Document Section Activation',
                      style: GoogleFonts.inter(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F172A),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'This machine requires a valid license key to access the Document Section.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: const Color(0xFF64748B),
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Machine ID Box Section
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Machine ID',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(
                              _machineId,
                              style: GoogleFonts.jetBrainsMono(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF0F172A),
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _copyMachineId,
                            icon: Icon(
                              _isCopied ? Icons.check_rounded : Icons.copy_rounded,
                              size: 16,
                              color: _isCopied
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFF1D6FDC),
                            ),
                            label: Text(
                              _isCopied ? 'Copied' : 'Copy ID',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _isCopied
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFF1D6FDC),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: _isCopied
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFCBD5E1),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // License Key Field Section
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'License Key',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _keyController,
                      maxLines: 3,
                      minLines: 3,
                      onChanged: (_) {
                        if (_errorMessage != null) {
                          setState(() {
                            _errorMessage = null;
                          });
                        }
                      },
                      decoration: InputDecoration(
                        hintText: 'Paste License Key here (e.g. APEXDESK-1.0:...)',
                        hintStyle: GoogleFonts.inter(
                          color: const Color(0xFF94A3B8),
                          fontSize: 13,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: Color(0xFF2563EB),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),

                    // Validation Error Text
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFFDC2626),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],

                    const SizedBox(height: 20),

                    // Action Buttons
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _handleActivate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1D6FDC),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Activate',
                                style: GoogleFonts.inter(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Optional File Import Button
                    TextButton.icon(
                      onPressed: _isSubmitting ? null : _handleImportFile,
                      icon: const Icon(
                        Icons.folder_open_rounded,
                        size: 18,
                        color: Color(0xFF64748B),
                      ),
                      label: Text(
                        'Import License File (.apexlic)',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Right Branding
          Positioned(
            right: 36,
            bottom: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'JOSHI SCALE',
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF0F4C81),
                        letterSpacing: 0.5,
                      ),
                    ),
                    Text(
                      '®',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF0F4C81),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Container(
                  width: 120,
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626),
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'WEIGHING TRUST SINCE 1960',
                  style: GoogleFonts.inter(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF64748B),
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
