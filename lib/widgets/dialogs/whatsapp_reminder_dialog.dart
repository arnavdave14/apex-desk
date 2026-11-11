import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';
import '../../models/document_model.dart';
import '../../providers/settings_provider.dart';
import '../../services/document_service.dart';
import '../../services/document_storage_service.dart';
import '../../services/whatsapp_template_service.dart';
import '../../theme/app_colors.dart';

class WhatsAppReminderDialog extends ConsumerStatefulWidget {
  final ProjectDocumentModel doc;
  final DateTime? dueDate;
  final bool sendDocumentAlso;

  const WhatsAppReminderDialog({
    super.key,
    required this.doc,
    this.dueDate,
    this.sendDocumentAlso = false,
  });

  static Future<void> show(
    BuildContext context, {
    required ProjectDocumentModel doc,
    DateTime? dueDate,
    bool sendDocumentAlso = false,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => WhatsAppReminderDialog(
        doc: doc,
        dueDate: dueDate,
        sendDocumentAlso: sendDocumentAlso,
      ),
    );
  }

  @override
  ConsumerState<WhatsAppReminderDialog> createState() =>
      _WhatsAppReminderDialogState();
}

class _WhatsAppReminderDialogState extends ConsumerState<WhatsAppReminderDialog> {
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _messageController;
  late DateTime? _effectiveDueDate;
  int? _daysRemaining;
  late bool _sendDocumentAlso;
  bool _isTemplateEditUnlocked = false;
  String _currentTemplate = WhatsAppTemplateService.fallbackDocumentCardTemplate;
  bool _isAttachingFile = false;

  @override
  void initState() {
    super.initState();
    _sendDocumentAlso = widget.sendDocumentAlso;
    _effectiveDueDate = widget.dueDate ?? _extractDueDate(widget.doc);

    if (_effectiveDueDate != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final due = DateTime(_effectiveDueDate!.year, _effectiveDueDate!.month,
          _effectiveDueDate!.day);
      _daysRemaining = due.difference(today).inDays;
    }

    final initialName = _extractClientName(widget.doc);
    final initialPhone = _extractClientPhone(widget.doc);

    _nameController = TextEditingController(text: initialName);
    _phoneController = TextEditingController(text: initialPhone);
    _messageController = TextEditingController();

    _loadTemplateAndBuildMessage(initialName);

    _nameController.addListener(_onFieldChanged);
  }

  Future<void> _loadTemplateAndBuildMessage(String clientName) async {
    final companySettings = ref.read(companySettingsProvider);
    final template = await WhatsAppTemplateService.getDocumentTemplate(
      companySettings: companySettings,
    );
    if (!mounted) return;
    final activeName = _nameController.text.trim().isNotEmpty
        ? _nameController.text.trim()
        : clientName;
    setState(() {
      _currentTemplate = template;
      _messageController.text = _formatMessage(clientName: activeName);
    });
  }

  String _formatMessage({required String clientName}) {
    final dateStr = _effectiveDueDate != null
        ? DateFormat('dd-MMM-yyyy').format(_effectiveDueDate!)
        : 'निकटतम तिथि';

    String daysText = '';
    final days = _daysRemaining;
    if (days != null) {
      if (days == 0) {
        daysText = ' (आज ही)';
      } else if (days == 1) {
        daysText = ' (कल)';
      } else if (days > 1) {
        daysText = ' ($days दिन में)';
      } else {
        daysText = ' (समय समाप्त हो चुका है)';
      }
    }

    return WhatsAppTemplateService.formatDocumentTemplate(
      _currentTemplate,
      clientName: clientName,
      dueDate: dateStr,
      daysText: daysText,
      companySettings: ref.read(companySettingsProvider),
    );
  }

  void _onFieldChanged() {
    if (_isTemplateEditUnlocked) return;
    final updatedMessage = _formatMessage(
      clientName: _nameController.text.trim().isEmpty
          ? 'व्यापारी / फर्म'
          : _nameController.text.trim(),
    );
    _messageController.text = updatedMessage;
  }

  Future<void> _saveAsDefaultTemplate() async {
    var rawTemplate = _messageController.text.trim();
    if (rawTemplate.isEmpty) return;

    final clientName = _nameController.text.trim();
    if (clientName.isNotEmpty && rawTemplate.contains(clientName)) {
      rawTemplate = rawTemplate.replaceAll(clientName, '{clientName}');
    } else {
      rawTemplate = rawTemplate.replaceFirst(
        RegExp(r'प्रिय ग्राहक\s+[^,\n]+'),
        'प्रिय ग्राहक {clientName}',
      );
    }

    await WhatsAppTemplateService.saveDocumentTemplate(rawTemplate);
    _currentTemplate = rawTemplate;
    setState(() {
      _isTemplateEditUnlocked = false;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Document Card default WhatsApp template saved!'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFieldChanged);
    _nameController.dispose();
    _phoneController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _extractClientName(ProjectDocumentModel doc) {
    final ext = doc.extractedData;
    final keys = [
      'नाम प्रस्तुतकर्ता',
      'name',
      'party_name',
      'firm_name',
      'applicant_name',
      'customer_name',
      'client_name',
      'payer_name',
    ];
    for (final k in keys) {
      if (ext.containsKey(k) &&
          ext[k] != null &&
          ext[k].toString().trim().isNotEmpty &&
          ext[k].toString().toLowerCase() != 'not found') {
        return ext[k].toString().trim();
      }
    }
    return doc.title.isNotEmpty ? doc.title : 'SHIV COMPUTER DHARAM KANTA';
  }

  String _extractClientPhone(ProjectDocumentModel doc) {
    final ext = doc.extractedData;
    final keys = [
      'phone',
      'mobile',
      'contact',
      'phone_number',
      'mobile_number',
      'संपर्क'
    ];
    for (final k in keys) {
      if (ext.containsKey(k) &&
          ext[k] != null &&
          ext[k].toString().trim().isNotEmpty &&
          ext[k].toString().toLowerCase() != 'not found') {
        return ext[k].toString().replaceAll(RegExp(r'[^\d+]'), '').trim();
      }
    }
    return '';
  }

  DateTime? _extractDueDate(ProjectDocumentModel doc) {
    final ext = doc.extractedData;
    final keys = [
      'due_date',
      'अगले सत्यापन का दिनांक',
      'next_verification_date',
      'next_date',
      'valid_till',
      'expiry_date',
    ];
    for (final k in keys) {
      if (ext.containsKey(k) && ext[k] != null) {
        final raw = ext[k].toString().trim();
        final parsed = DateTime.tryParse(raw);
        if (parsed != null) return parsed;
        try {
          return DateFormat('dd MMM yyyy').parse(raw);
        } catch (_) {}
      }
    }
    return null;
  }

  Future<void> _copyMessage() async {
    await Clipboard.setData(ClipboardData(text: _messageController.text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(LucideIcons.checkCheck, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text('WhatsApp संदेश क्लिपबोर्ड में कॉपी हो गया!'),
            ],
          ),
          backgroundColor: Color(0xFF10B981),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openWhatsApp() async {
    String rawPhone = _phoneController.text.replaceAll(RegExp(r'[^\d]'), '');

    // Format Indian 10-digit number to include country code 91
    if (rawPhone.length == 10) {
      rawPhone = '91$rawPhone';
    } else if (rawPhone.startsWith('0') && rawPhone.length == 11) {
      rawPhone = '91${rawPhone.substring(1)}';
    }

    final encodedText = Uri.encodeComponent(_messageController.text);
    final urlString = rawPhone.isNotEmpty
        ? 'https://wa.me/$rawPhone?text=$encodedText'
        : 'https://wa.me/?text=$encodedText';

    File? preparedFile;

    if (_sendDocumentAlso) {
      setState(() => _isAttachingFile = true);
      try {
        final doc = widget.doc;
        final bytes = await DocumentService().downloadDocumentBytes(doc.id);
        if (bytes == null || bytes.isEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Document file could not be retrieved from server. Sending text message only.'),
                backgroundColor: AppColors.error,
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
        } else {
          final filename = doc.originalFilename.isNotEmpty ? doc.originalFilename : 'document_${doc.id}.pdf';
          final file = await DocumentStorageService.instance.saveDownloadFile(filename, bytes);
          if (await file.exists() && await file.length() > 0) {
            preparedFile = file;
            if (Platform.isWindows) {
              try {
                await Process.run('powershell', ['-NoProfile', '-Command', "Set-Clipboard -Path '${file.path}'"]);
              } catch (e) {
                debugPrint('Set-Clipboard error: $e');
              }
              try {
                await Process.run('explorer.exe', ['/select,', file.path]);
              } catch (e) {
                debugPrint('explorer select error: $e');
              }
            }
          } else {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Saved document file is not readable. Cannot attach.'),
                  backgroundColor: AppColors.error,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          }
        }
      } catch (e) {
        debugPrint('Error preparing attachment: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Attachment preparation error: $e'),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isAttachingFile = false);
      }
    }

    final uri = Uri.parse(urlString);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }

      if (preparedFile != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(LucideIcons.paperclip, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Document prepared: "${p.basename(preparedFile.path)}". Press Ctrl+V in WhatsApp to attach.',
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('WhatsApp error: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final badgeColor = (_daysRemaining != null && _daysRemaining! <= 7)
        ? const Color(0xFFF59E0B) // Amber
        : AppColors.primary;

    final dateLabel = _effectiveDueDate != null
        ? DateFormat('dd MMM yyyy').format(_effectiveDueDate!)
        : 'Unknown';

    String daysBadgeText = 'Due Date: $dateLabel';
    if (_daysRemaining != null) {
      if (_daysRemaining! == 0) {
        daysBadgeText = 'Expiring Today! (Due: $dateLabel)';
      } else if (_daysRemaining! == 1) {
        daysBadgeText = 'Expiring Tomorrow! (Due: $dateLabel)';
      } else if (_daysRemaining! > 1) {
        daysBadgeText = 'Expiring in $_daysRemaining Days (Due: $dateLabel)';
      } else {
        daysBadgeText =
            'Expired ${-_daysRemaining!} Days Ago (Due: $dateLabel)';
      }
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyM, control: true): () {
          setState(() {
            _isTemplateEditUnlocked = true;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Default Template Edit Mode Unlocked (Ctrl+M)'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: Container(
              width: 580,
              constraints: const BoxConstraints(maxHeight: 740),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E2433) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.08),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 16, 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF25D366).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const FaIcon(
                            FontAwesomeIcons.whatsapp,
                            color: Color(0xFF25D366),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'WhatsApp Expiry Reminder',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            LucideIcons.x,
                            size: 18,
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1, thickness: 1),

                  // ── Body ──
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Dynamic Due Date Badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: badgeColor.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _daysRemaining != null && _daysRemaining! <= 7
                                      ? LucideIcons.alertTriangle
                                      : LucideIcons.calendar,
                                  size: 14,
                                  color: badgeColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  daysBadgeText,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: badgeColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Input Fields Row: Client Name & Phone Number
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Client Name
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Client / Firm Name',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? AppColors.textSecondaryDark
                                            : AppColors.textSecondaryLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _nameController,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? AppColors.textPrimaryDark
                                            : AppColors.textPrimaryLight,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Enter Client Name',
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 11),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: BorderSide(
                                            color: isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.12)
                                                : const Color(0xFFCBD5E1),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),

                              // Phone Number
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Phone Number',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? AppColors.textSecondaryDark
                                            : AppColors.textSecondaryLight,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _phoneController,
                                      keyboardType: TextInputType.phone,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDark
                                            ? AppColors.textPrimaryDark
                                            : AppColors.textPrimaryLight,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: '98298-36235 / 10 digits',
                                        prefixIcon: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 10),
                                          margin: const EdgeInsets.only(right: 8),
                                          decoration: BoxDecoration(
                                            border: Border(
                                              right: BorderSide(
                                                color: isDark
                                                    ? Colors.white
                                                        .withValues(alpha: 0.1)
                                                    : const Color(0xFFCBD5E1),
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            '+91',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? AppColors.textPrimaryDark
                                                  : AppColors.textPrimaryLight,
                                            ),
                                          ),
                                        ),
                                        prefixIconConstraints: const BoxConstraints(
                                            minWidth: 0, minHeight: 0),
                                        isDense: true,
                                        contentPadding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 11),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: BorderSide(
                                            color: isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.12)
                                                : const Color(0xFFCBD5E1),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // ── Send document also Checkbox Tile ──
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _sendDocumentAlso
                                  ? const Color(0xFF25D366).withValues(alpha: 0.08)
                                  : (isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF1F5F9)),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: _sendDocumentAlso
                                    ? const Color(0xFF25D366).withValues(alpha: 0.3)
                                    : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: Checkbox(
                                    value: _sendDocumentAlso,
                                    onChanged: (v) => setState(() => _sendDocumentAlso = v ?? false),
                                    activeColor: const Color(0xFF25D366),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Send document also',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${widget.doc.originalFilename.isNotEmpty ? widget.doc.originalFilename : widget.doc.title} (${widget.doc.formattedFileSize})',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                if (_sendDocumentAlso)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF25D366).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.paperclip, size: 12, color: Color(0xFF25D366)),
                                        SizedBox(width: 4),
                                        Text(
                                          'Attachment Ready',
                                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF25D366)),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // ── Template Edit Unlocked Banner (Ctrl+M) ──
                          if (_isTemplateEditUnlocked) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(LucideIcons.unlock, size: 14, color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  const Expanded(
                                    child: Text(
                                      'Default Template Edit Mode Unlocked',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                                    ),
                                  ),
                                  FilledButton.icon(
                                    onPressed: _saveAsDefaultTemplate,
                                    icon: const Icon(LucideIcons.save, size: 12),
                                    label: const Text('Save as Default', style: TextStyle(fontSize: 11)),
                                    style: FilledButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // Message Preview Header
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'Message Preview',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.textSecondaryDark
                                        : AppColors.textSecondaryLight,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _isTemplateEditUnlocked ? 'Template Edit Mode' : 'Editable',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontStyle: FontStyle.italic,
                                  color: _isTemplateEditUnlocked ? AppColors.primary : (isDark ? Colors.white38 : Colors.black38),
                                  fontWeight: _isTemplateEditUnlocked ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Message Card
                          Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF131824)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: TextField(
                              controller: _messageController,
                              maxLines: 8,
                              minLines: 6,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.textPrimaryLight,
                              ),
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.all(14),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const Divider(height: 1, thickness: 1),

                  // ── Footer Actions ──
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        // Copy Message Button
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _copyMessage,
                            icon: const Icon(LucideIcons.copy, size: 16),
                            label: const Text('Copy Message'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              side: BorderSide(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.2)
                                    : const Color(0xFFCBD5E1),
                              ),
                              foregroundColor: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.textPrimaryLight,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Open WhatsApp Button
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isAttachingFile ? null : _openWhatsApp,
                            icon: _isAttachingFile
                                ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const FaIcon(FontAwesomeIcons.whatsapp, size: 17),
                            label: Text(
                              _isAttachingFile ? 'Preparing...' : 'Open WhatsApp',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF25D366),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                              elevation: 2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
