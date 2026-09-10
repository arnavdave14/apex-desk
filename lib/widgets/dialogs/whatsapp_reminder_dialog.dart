import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/document_model.dart';
import '../../theme/app_colors.dart';

class WhatsAppReminderDialog extends StatefulWidget {
  final ProjectDocumentModel doc;
  final DateTime? dueDate;

  const WhatsAppReminderDialog({
    super.key,
    required this.doc,
    this.dueDate,
  });

  static Future<void> show(
    BuildContext context, {
    required ProjectDocumentModel doc,
    DateTime? dueDate,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => WhatsAppReminderDialog(
        doc: doc,
        dueDate: dueDate,
      ),
    );
  }

  @override
  State<WhatsAppReminderDialog> createState() => _WhatsAppReminderDialogState();
}

class _WhatsAppReminderDialogState extends State<WhatsAppReminderDialog> {
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _messageController;
  late DateTime? _effectiveDueDate;
  int? _daysRemaining;

  @override
  void initState() {
    super.initState();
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

    final initialMessage = _buildHindiMessage(
      clientName: initialName,
      dueDate: _effectiveDueDate,
      daysRemaining: _daysRemaining,
    );

    _messageController = TextEditingController(text: initialMessage);

    _nameController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    final updatedMessage = _buildHindiMessage(
      clientName: _nameController.text.trim().isEmpty
          ? 'व्यापारी / फर्म'
          : _nameController.text.trim(),
      dueDate: _effectiveDueDate,
      daysRemaining: _daysRemaining,
    );
    _messageController.text = updatedMessage;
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

  String _buildHindiMessage({
    required String clientName,
    DateTime? dueDate,
    int? daysRemaining,
  }) {
    final dateStr = dueDate != null
        ? DateFormat('dd-MMM-yyyy').format(dueDate)
        : 'निकटतम तिथि';

    String daysText = '';
    if (daysRemaining != null) {
      if (daysRemaining == 0) {
        daysText = ' (आज ही)';
      } else if (daysRemaining == 1) {
        daysText = ' (कल)';
      } else if (daysRemaining > 1) {
        daysText = ' ($daysRemaining दिन में)';
      } else {
        daysText = ' (समय समाप्त हो चुका है)';
      }
    }

    return 'प्रिय ग्राहक $clientName,\n\n'
        'यह एक अनुस्मारक (Reminder) है कि आपके धर्मकांटे का Weighbridge Verification Certificate (धर्मकांटा सत्यापन प्रमाण पत्र) $dateStr$daysText को नवीनीकरण (Renewal) के लिए देय है।\n\n'
        'सुचारू संचालन और समय पर नवीनीकरण के लिए कृपया समय रहते आवश्यक प्रक्रिया पूर्ण कराएं।\n\n'
        'Thank you,\n\n'
        'SANJEEV JOSHI -  85608-61975\n'
        'DEVI LAL JOSHI - 98298-36235\n'
        'JOSHI SCALES';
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

    final uri = Uri.parse(urlString);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('WhatsApp खोलने में असमर्थ: $e'),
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

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: Container(
          width: 580,
          constraints: const BoxConstraints(maxHeight: 720),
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

                      // Message Preview Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Message Preview (Hindi Template)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          Text(
                            'Editable',
                            style: TextStyle(
                              fontSize: 10,
                              fontStyle: FontStyle.italic,
                              color: isDark ? Colors.white38 : Colors.black38,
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
                        onPressed: _openWhatsApp,
                        icon: const FaIcon(FontAwesomeIcons.whatsapp, size: 17),
                        label: const Text(
                          'Open WhatsApp',
                          style: TextStyle(fontWeight: FontWeight.bold),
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
    );
  }
}
