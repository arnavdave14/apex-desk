import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/inquiry_model.dart';
import '../providers/settings_provider.dart';
import '../services/api_config.dart';

class PdfGenerator {
  /// Generates a professional, client-facing Project Requirement Summary PDF
  /// with dynamic company branding and multi-page support.
  /// Generates raw PDF bytes for a professional, client-facing Project Requirement Summary PDF
  static Future<Uint8List> buildLeadPdfBytes(
    InquiryModel inquiry,
    CompanySettings companySettings,
  ) async {
    final pdf = pw.Document();

    // Standard fonts
    final font = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();
    final fontOblique = pw.Font.helveticaOblique();

    // Resolve company logo bytes dynamically from settings
    final Uint8List? logoBytes =
        await _resolveLogoBytes(companySettings.companyLogoUrl);

    // Color Palette: Clean, Light, Professional business document style
    final brandColor = _parseAccentColor(companySettings.primaryAccentColor);
    const darkText = PdfColor.fromInt(0xFF0F172A); // Slate 900
    const bodyText = PdfColor.fromInt(0xFF334155); // Slate 700
    const mutedText = PdfColor.fromInt(0xFF64748B); // Slate 500
    const borderColor = PdfColor.fromInt(0xFFE2E8F0); // Slate 200
    const cardBg = PdfColor.fromInt(0xFFF8FAFC); // Slate 50

    final now = DateTime.now();
    final dateFormat = DateFormat('dd MMMM yyyy');
    final formattedDate = dateFormat.format(now);

    // Lead ID formatting for reference
    final leadRef = inquiry.id.startsWith('LD')
        ? inquiry.id
        : 'LD-${inquiry.id.padLeft(4, '0')}';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 32),
        footer: (pw.Context context) {
          return _buildRunningFooter(
            context,
            companySettings,
            font,
            mutedText,
            borderColor,
          );
        },
        build: (pw.Context context) {
          return [
            // ─── Header ───
            _buildHeader(
              companySettings,
              logoBytes,
              leadRef,
              formattedDate,
              font,
              fontBold,
              brandColor,
              darkText,
              mutedText,
            ),
            pw.SizedBox(height: 12),
            pw.Divider(color: borderColor, thickness: 1),
            pw.SizedBox(height: 14),

            // ─── Section 1: Client Details ───
            _buildSectionHeader('CLIENT DETAILS', fontBold, brandColor),
            pw.SizedBox(height: 6),
            _buildClientDetailsCard(
              inquiry,
              font,
              fontBold,
              darkText,
              bodyText,
              mutedText,
              borderColor,
              cardBg,
            ),
            pw.SizedBox(height: 14),

            // ─── Section 2: Project Details ───
            _buildSectionHeader('PROJECT DETAILS', fontBold, brandColor),
            pw.SizedBox(height: 6),
            _buildProjectDetailsCard(
              inquiry,
              font,
              fontBold,
              darkText,
              bodyText,
              mutedText,
              borderColor,
              cardBg,
            ),
            pw.SizedBox(height: 14),

            // ─── Section 3: Requirement ───
            _buildSectionHeader('REQUIREMENT', fontBold, brandColor),
            pw.SizedBox(height: 6),
            _buildRequirementCard(
              inquiry,
              font,
              bodyText,
              borderColor,
              cardBg,
            ),

            // ─── Section 4: Next Step (Client-facing only, if available) ───
            if (_hasNextStep(inquiry)) ...[
              pw.SizedBox(height: 14),
              _buildSectionHeader('NEXT STEP', fontBold, brandColor),
              pw.SizedBox(height: 6),
              _buildNextStepCard(
                inquiry,
                font,
                fontBold,
                darkText,
                bodyText,
                mutedText,
                borderColor,
                cardBg,
              ),
            ],

            pw.SizedBox(height: 20),

            // ─── Note / Closing Statement ───
            pw.Container(
              alignment: pw.Alignment.center,
              padding: const pw.EdgeInsets.symmetric(vertical: 8),
              child: pw.Text(
                'Thank you for your interest in ${companySettings.companyName}. This requirement summary is prepared for discussion and review.',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                    font: fontOblique, fontSize: 8.5, color: mutedText),
              ),
            ),
          ];
        },
      ),
    );

    return await pdf.save();
  }

  /// Generates a professional, client-facing Project Requirement Summary PDF
  /// with dynamic company branding and multi-page support.
  static Future<String> generateLeadPdf(
    InquiryModel inquiry,
    CompanySettings companySettings,
  ) async {
    final bytes = await buildLeadPdfBytes(inquiry, companySettings);
    return await _savePdfToStorage(inquiry, bytes);
  }

  // ─── Header Widget ─────────────────────────────────────────────
  static pw.Widget _buildHeader(
    CompanySettings companySettings,
    Uint8List? logoBytes,
    String leadRef,
    String formattedDate,
    pw.Font font,
    pw.Font fontBold,
    PdfColor brandColor,
    PdfColor darkText,
    PdfColor mutedText,
  ) {
    final companyName = companySettings.companyName.trim().isNotEmpty
        ? companySettings.companyName.trim()
        : 'Company Name';

    final tagline = companySettings.loginTagline.trim().replaceAll('\n', ' | ');

    // Contact info line (Phone | Email | Website)
    final contactParts = <String>[];
    if (companySettings.supportPhone.trim().isNotEmpty) {
      contactParts.add(companySettings.supportPhone.trim());
    }
    if (companySettings.contactEmail.trim().isNotEmpty) {
      contactParts.add(companySettings.contactEmail.trim());
    }
    if (companySettings.officeAddress.trim().isNotEmpty) {
      contactParts.add(companySettings.officeAddress.trim());
    }

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        // Left: Branding (Logo + Name + Contact)
        pw.Expanded(
          flex: 6,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logoBytes != null) ...[
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Image(
                      pw.MemoryImage(logoBytes),
                      height: 42,
                      fit: pw.BoxFit.contain,
                    ),
                    pw.SizedBox(width: 10),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            companyName,
                            style: pw.TextStyle(
                                font: fontBold, fontSize: 14, color: darkText),
                          ),
                          if (tagline.isNotEmpty)
                            pw.Text(
                              tagline,
                              style: pw.TextStyle(
                                  font: font, fontSize: 8.5, color: mutedText),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ] else ...[
                pw.Text(
                  companyName,
                  style: pw.TextStyle(
                      font: fontBold, fontSize: 16, color: darkText),
                ),
                if (tagline.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    tagline,
                    style:
                        pw.TextStyle(font: font, fontSize: 9, color: mutedText),
                  ),
                ],
              ],
              if (contactParts.isNotEmpty) ...[
                pw.SizedBox(height: 5),
                pw.Text(
                  contactParts.join('  |  '),
                  style:
                      pw.TextStyle(font: font, fontSize: 8, color: mutedText),
                ),
              ],
            ],
          ),
        ),

        pw.SizedBox(width: 16),

        // Right: Document Title & Meta
        pw.Expanded(
          flex: 4,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'PROJECT REQUIREMENT\nSUMMARY',
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                  font: fontBold,
                  fontSize: 11.5,
                  color: brandColor,
                  lineSpacing: 1.2,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'Ref: $leadRef',
                style: pw.TextStyle(
                    font: fontBold, fontSize: 8.5, color: darkText),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Date: $formattedDate',
                style:
                    pw.TextStyle(font: font, fontSize: 8.5, color: mutedText),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── Section Header ───────────────────────────────────────────
  static pw.Widget _buildSectionHeader(
    String title,
    pw.Font fontBold,
    PdfColor brandColor,
  ) {
    return pw.Container(
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          bottom:
              pw.BorderSide(color: PdfColor.fromInt(0xFFCBD5E1), width: 0.8),
        ),
      ),
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          font: fontBold,
          fontSize: 9.5,
          color: brandColor,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  // ─── Client Details Card ──────────────────────────────────────
  static pw.Widget _buildClientDetailsCard(
    InquiryModel inquiry,
    pw.Font font,
    pw.Font fontBold,
    PdfColor darkText,
    PdfColor bodyText,
    PdfColor mutedText,
    PdfColor borderColor,
    PdfColor cardBg,
  ) {
    final rows = <pw.Widget>[];

    // Client Name
    if (inquiry.clientName.trim().isNotEmpty) {
      rows.add(_buildDetailRow('Client Name', inquiry.clientName.trim(), font,
          fontBold, darkText, mutedText));
    }

    // Company / Business Name
    if (inquiry.companyName.trim().isNotEmpty) {
      rows.add(_buildDetailRow('Company / Business', inquiry.companyName.trim(),
          font, fontBold, bodyText, mutedText));
    }

    // Phone Numbers (Primary + secondary contacts)
    final phoneItems = <String>[];
    if (inquiry.clientPhone.trim().isNotEmpty) {
      phoneItems.add(inquiry.clientPhone.trim());
    }
    for (var c in inquiry.contacts) {
      if (c.phoneNumber.trim().isNotEmpty &&
          !phoneItems.contains(c.phoneNumber.trim())) {
        final label = c.contactType.isNotEmpty ? ' (${c.contactType})' : '';
        phoneItems.add('${c.phoneNumber.trim()}$label');
      }
    }
    if (phoneItems.isNotEmpty) {
      rows.add(_buildDetailRow(
          'Phone', phoneItems.join(', '), font, fontBold, bodyText, mutedText));
    }

    // Email Address
    if (inquiry.clientEmail.trim().isNotEmpty) {
      rows.add(_buildDetailRow('Email', inquiry.clientEmail.trim(), font,
          fontBold, bodyText, mutedText));
    }

    // Preferred Contact Method (if specified)
    if (inquiry.preferredContactMethod != null &&
        inquiry.preferredContactMethod!.trim().isNotEmpty) {
      rows.add(_buildDetailRow(
          'Preferred Contact',
          inquiry.preferredContactMethod!.trim(),
          font,
          fontBold,
          bodyText,
          mutedText));
    }

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: cardBg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: borderColor, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  // ─── Project Details Card ─────────────────────────────────────
  static pw.Widget _buildProjectDetailsCard(
    InquiryModel inquiry,
    pw.Font font,
    pw.Font fontBold,
    PdfColor darkText,
    PdfColor bodyText,
    PdfColor mutedText,
    PdfColor borderColor,
    PdfColor cardBg,
  ) {
    final rows = <pw.Widget>[];

    // Project / Service Interest
    final projectName = inquiry.projectName.trim().isNotEmpty
        ? inquiry.projectName.trim()
        : 'Project Requirement / Solution';
    rows.add(_buildDetailRow(
        'Project / Service', projectName, font, fontBold, darkText, mutedText));

    // Requirement Type
    if (inquiry.requirementType != null &&
        inquiry.requirementType!.trim().isNotEmpty) {
      rows.add(_buildDetailRow(
          'Requirement Type',
          inquiry.requirementType!.trim(),
          font,
          fontBold,
          bodyText,
          mutedText));
    }

    // Expected Decision / Target Timeline (if set)
    if (inquiry.expectedDecisionDate != null) {
      final formattedDecision =
          DateFormat('dd MMMM yyyy').format(inquiry.expectedDecisionDate!);
      rows.add(_buildDetailRow('Target Decision', formattedDecision, font,
          fontBold, bodyText, mutedText));
    }

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: cardBg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: borderColor, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: rows,
      ),
    );
  }

  // ─── Requirement Card ─────────────────────────────────────────
  static pw.Widget _buildRequirementCard(
    InquiryModel inquiry,
    pw.Font font,
    PdfColor bodyText,
    PdfColor borderColor,
    PdfColor cardBg,
  ) {
    final rawText = (inquiry.requirements != null &&
            inquiry.requirements!.trim().isNotEmpty)
        ? inquiry.requirements!.trim()
        : inquiry.details.trim();

    final cleanText = rawText.isNotEmpty
        ? rawText
        : 'No specific requirements described yet.';

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: cardBg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: borderColor, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: _formatRequirementParagraphs(cleanText, font, bodyText),
      ),
    );
  }

  // ─── Next Step Card (Client-facing) ───────────────────────────
  static pw.Widget _buildNextStepCard(
    InquiryModel inquiry,
    pw.Font font,
    pw.Font fontBold,
    PdfColor darkText,
    PdfColor bodyText,
    PdfColor mutedText,
    PdfColor borderColor,
    PdfColor cardBg,
  ) {
    String label = 'Next Discussion';
    String value = '';

    if (inquiry.nextFollowup != null) {
      label = 'Next Discussion';
      value =
          DateFormat('dd MMMM yyyy, hh:mm a').format(inquiry.nextFollowup!);
    } else if (inquiry.expectedDecisionDate != null) {
      label = 'Target Decision';
      value = DateFormat('dd MMMM yyyy').format(inquiry.expectedDecisionDate!);
    }

    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: cardBg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: borderColor, width: 0.8),
      ),
      child: _buildDetailRow(label, value, font, fontBold, bodyText, mutedText),
    );
  }

  // ─── Running Footer ───────────────────────────────────────────
  static pw.Widget _buildRunningFooter(
    pw.Context context,
    CompanySettings companySettings,
    pw.Font font,
    PdfColor mutedText,
    PdfColor borderColor,
  ) {
    final companyName = companySettings.companyName.trim().isNotEmpty
        ? companySettings.companyName.trim()
        : 'ApexDesk';

    final contactItems = <String>[];
    if (companySettings.supportPhone.trim().isNotEmpty) {
      contactItems.add(companySettings.supportPhone.trim());
    }
    if (companySettings.contactEmail.trim().isNotEmpty) {
      contactItems.add(companySettings.contactEmail.trim());
    }

    final contactLine =
        contactItems.isNotEmpty ? '  |  ${contactItems.join('  |  ')}' : '';

    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: borderColor, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '$companyName$contactLine',
            style: pw.TextStyle(font: font, fontSize: 8, color: mutedText),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(font: font, fontSize: 8, color: mutedText),
          ),
        ],
      ),
    );
  }

  // ─── Detail Key-Value Row Helper ──────────────────────────────
  static pw.Widget _buildDetailRow(
    String label,
    String value,
    pw.Font font,
    pw.Font fontBold,
    PdfColor valueColor,
    PdfColor labelColor,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 120,
            child: pw.Text(
              label,
              style:
                  pw.TextStyle(font: fontBold, fontSize: 9, color: labelColor),
            ),
          ),
          pw.Expanded(
            child: pw.Text(
              value,
              style: pw.TextStyle(font: font, fontSize: 9.5, color: valueColor),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Format Requirement Lines / Paragraphs ────────────────────
  static List<pw.Widget> _formatRequirementParagraphs(
    String text,
    pw.Font font,
    PdfColor textColor,
  ) {
    final clean = text
        .replaceAll('\u276F', '>')
        .replaceAll('❯', '>')
        .replaceAll('›', '>')
        .replaceAll('‹', '<')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('…', '...');
    final lines = clean.split('\n');
    final widgets = <pw.Widget>[];

    for (var rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        widgets.add(pw.SizedBox(height: 4));
        continue;
      }

      // Check if line looks like a bullet item
      final isBullet = line.startsWith('-') ||
          line.startsWith('*') ||
          line.startsWith('•') ||
          line.startsWith('>');
      final cleanLine = isBullet ? line.substring(1).trim() : line;

      if (isBullet) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4, left: 6),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 4, right: 6),
                  width: 3.5,
                  height: 3.5,
                  decoration: pw.BoxDecoration(
                    color: textColor,
                    shape: pw.BoxShape.circle,
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    cleanLine,
                    style: pw.TextStyle(
                        font: font,
                        fontSize: 9.5,
                        color: textColor,
                        lineSpacing: 1.3),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Text(
              cleanLine,
              style: pw.TextStyle(
                  font: font,
                  fontSize: 9.5,
                  color: textColor,
                  lineSpacing: 1.35),
            ),
          ),
        );
      }
    }

    return widgets;
  }

  // ─── Check Client-facing Next Step ────────────────────────────
  static bool _hasNextStep(InquiryModel inquiry) {
    return inquiry.nextFollowup != null || inquiry.expectedDecisionDate != null;
  }

  // ─── Logo Bytes Resolver ──────────────────────────────────────
  static Future<Uint8List?> _resolveLogoBytes(String logoUrl) async {
    final trimmed = logoUrl.trim();
    if (trimmed.isEmpty) return null;

    try {
      // 1. Base64 Data URI
      if (trimmed.startsWith('data:image')) {
        final commaIndex = trimmed.indexOf(',');
        if (commaIndex != -1) {
          final base64String = trimmed.substring(commaIndex + 1);
          return base64Decode(base64String);
        }
      }

      // 2. HTTP / HTTPS URL
      if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
        final response = await http
            .get(Uri.parse(trimmed))
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      }

      // 3. Relative backend path
      if (trimmed.startsWith('/')) {
        final fullUrl = '${ApiConfig.baseUrl}$trimmed';
        final response = await http
            .get(Uri.parse(fullUrl))
            .timeout(const Duration(seconds: 4));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      }

      // 4. Local File Path (non-web)
      if (!kIsWeb) {
        final localFile = File(trimmed);
        if (await localFile.exists()) {
          return await localFile.readAsBytes();
        }
      }
    } catch (e) {
      debugPrint('PdfGenerator: Could not load logo image ($e)');
    }

    return null;
  }

  // ─── Accent Color Parser ──────────────────────────────────────
  static PdfColor _parseAccentColor(String hex) {
    try {
      String clean = hex
          .replaceAll('#', '')
          .replaceAll('0x', '')
          .replaceAll('0X', '')
          .trim();
      if (clean.length == 6) clean = 'FF$clean';
      if (clean.length == 8) {
        final val = int.parse(clean, radix: 16);
        return PdfColor.fromInt(val);
      }
    } catch (_) {}
    return const PdfColor.fromInt(0xFF4F46E5); // Indigo default
  }

  // ─── Save / Export PDF to User Accessible Storage ─────────────
  static Future<String> _savePdfToStorage(
    InquiryModel inquiry,
    Uint8List bytes,
  ) async {
    // 1. Sanitize Client Name & Lead ID
    final clientNameClean = inquiry.clientName
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')
        .replaceAll(RegExp(r'_+'), '_');

    final leadIdClean =
        inquiry.id.trim().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');

    final clientPart = clientNameClean.isNotEmpty ? clientNameClean : 'Client';
    final leadPart = leadIdClean.isNotEmpty
        ? (leadIdClean.startsWith('LD') ? leadIdClean : 'LD$leadIdClean')
        : 'LD0001';

    final baseFileName = 'Project_Requirement_Summary_${clientPart}_$leadPart';

    // 2. Web Handling
    if (kIsWeb) {
      await Printing.sharePdf(bytes: bytes, filename: '$baseFileName.pdf');
      return '$baseFileName.pdf';
    }

    // 3. Desktop / Mobile Directory Resolution (Documents/Lead PDFs)
    Directory baseDir;
    try {
      baseDir = (await getDownloadsDirectory()) ??
          (await getApplicationDocumentsDirectory());
    } catch (_) {
      baseDir = await getApplicationDocumentsDirectory();
    }

    final targetFolder =
        Directory('${baseDir.path}${Platform.pathSeparator}Lead PDFs');
    if (!await targetFolder.exists()) {
      await targetFolder.create(recursive: true);
    }

    // 4. Duplicate Safe Filename Generation
    String finalPath =
        '${targetFolder.path}${Platform.pathSeparator}$baseFileName.pdf';
    int suffix = 1;
    while (await File(finalPath).exists()) {
      finalPath =
          '${targetFolder.path}${Platform.pathSeparator}$baseFileName ($suffix).pdf';
      suffix++;
    }

    // 5. Write to storage
    final file = File(finalPath);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Generates a sanitized, work-only Requirement PDF for Employees
  /// Explicitly EXCLUDES: client phone, email, client company name, our company contact info, budget, and commercial data.
  /// Generates raw PDF bytes for an internal Employee Requirement Work Order
  static Future<Uint8List> buildEmployeeRequirementPdfBytes(
      InquiryModel inquiry) async {
    final pdf = pw.Document();

    final font = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();
    final fontOblique = pw.Font.helveticaOblique();

    const brandColor = PdfColor.fromInt(0xFF2563EB); // Royal Blue
    const darkText = PdfColor.fromInt(0xFF0F172A); // Slate 900
    const bodyText = PdfColor.fromInt(0xFF334155); // Slate 700
    const mutedText = PdfColor.fromInt(0xFF64748B); // Slate 500
    const borderColor = PdfColor.fromInt(0xFFE2E8F0); // Slate 200
    const cardBg = PdfColor.fromInt(0xFFF8FAFC); // Slate 50

    final now = DateTime.now();
    final dateFormat = DateFormat('dd MMMM yyyy');
    final formattedDate = dateFormat.format(now);

    final leadRef = inquiry.id.startsWith('LD')
        ? inquiry.id
        : 'LD-${inquiry.id.padLeft(4, '0')}';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 36, vertical: 32),
        footer: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.only(top: 8),
            decoration: const pw.BoxDecoration(
              border:
                  pw.Border(top: pw.BorderSide(color: borderColor, width: 0.8)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'CONFIDENTIAL | Internal Work Order Document | $leadRef',
                  style:
                      pw.TextStyle(font: font, fontSize: 8, color: mutedText),
                ),
                pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: pw.TextStyle(
                      font: fontBold, fontSize: 8, color: mutedText),
                ),
              ],
            ),
          );
        },
        build: (pw.Context context) {
          return [
            // ─── Header ───
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: pw.BoxDecoration(
                color: brandColor,
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'LEAD REQUIREMENT WORK ORDER',
                        style: pw.TextStyle(
                          font: fontBold,
                          fontSize: 14,
                          color: const PdfColor(1, 1, 1),
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'Project: ${inquiry.projectName.isNotEmpty ? inquiry.projectName : "Scope Summary"}',
                        style: pw.TextStyle(
                          font: font,
                          fontSize: 9.5,
                          color: const PdfColor(0.9, 0.9, 1),
                        ),
                      ),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        leadRef,
                        style: pw.TextStyle(
                          font: fontBold,
                          fontSize: 13,
                          color: const PdfColor(1, 1, 1),
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'Date: $formattedDate',
                        style: pw.TextStyle(
                          font: font,
                          fontSize: 8.5,
                          color: const PdfColor(0.9, 0.9, 1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // ─── Section 1: Work Order Metadata ───
            pw.Text(
              'WORK ORDER OVERVIEW',
              style:
                  pw.TextStyle(font: fontBold, fontSize: 10, color: brandColor),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: cardBg,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: borderColor, width: 0.8),
              ),
              child: pw.Row(
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Priority',
                            style: pw.TextStyle(
                                font: font, fontSize: 8, color: mutedText)),
                        pw.SizedBox(height: 2),
                        pw.Text(inquiry.priority,
                            style: pw.TextStyle(
                                font: fontBold,
                                fontSize: 9.5,
                                color: darkText)),
                      ],
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Status',
                            style: pw.TextStyle(
                                font: font, fontSize: 8, color: mutedText)),
                        pw.SizedBox(height: 2),
                        pw.Text(inquiry.status,
                            style: pw.TextStyle(
                                font: fontBold,
                                fontSize: 9.5,
                                color: darkText)),
                      ],
                    ),
                  ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Target Delivery',
                            style: pw.TextStyle(
                                font: font, fontSize: 8, color: mutedText)),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          inquiry.expectedDelivery != null
                              ? DateFormat('dd MMM yyyy')
                                  .format(inquiry.expectedDelivery!)
                              : 'Not specified',
                          style: pw.TextStyle(
                              font: fontBold, fontSize: 9.5, color: darkText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),

            // ─── Section 2: Technical Requirements ───
            pw.Text(
              'TECHNICAL REQUIREMENTS & SCOPE',
              style:
                  pw.TextStyle(font: fontBold, fontSize: 10, color: brandColor),
            ),
            pw.SizedBox(height: 6),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: cardBg,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: borderColor, width: 0.8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: _formatRequirementParagraphs(
                  (inquiry.requirements != null &&
                          inquiry.requirements!.trim().isNotEmpty)
                      ? inquiry.requirements!.trim()
                      : (inquiry.details.trim().isNotEmpty
                          ? inquiry.details.trim()
                          : 'Detailed requirement specification pending.'),
                  font,
                  bodyText,
                ),
              ),
            ),

            if (inquiry.assignmentNote != null &&
                inquiry.assignmentNote!.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              pw.Text(
                'ASSIGNMENT INSTRUCTIONS',
                style: pw.TextStyle(
                    font: fontBold, fontSize: 10, color: brandColor),
              ),
              pw.SizedBox(height: 6),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: const PdfColor(0.96, 0.98, 1),
                  borderRadius: pw.BorderRadius.circular(6),
                  border: pw.Border.all(
                      color: const PdfColor(0.8, 0.88, 1), width: 0.8),
                ),
                child: pw.Text(
                  inquiry.assignmentNote!
                      .replaceAll('\u276F', '>')
                      .replaceAll('❯', '>')
                      .replaceAll('—', '-')
                      .replaceAll('–', '-'),
                  style: pw.TextStyle(
                      font: fontOblique, fontSize: 9, color: bodyText),
                ),
              ),
            ],

            pw.SizedBox(height: 24),
            pw.Container(
              alignment: pw.Alignment.center,
              child: pw.Text(
                'Strictly for internal task execution. Do not distribute externally.',
                style: pw.TextStyle(
                    font: fontOblique, fontSize: 8, color: mutedText),
              ),
            ),
          ];
        },
      ),
    );

    return await pdf.save();
  }

  /// Generates a sanitized, work-only Requirement PDF for Employees
  /// Explicitly EXCLUDES: client phone, email, client company name, our company contact info, budget, and commercial data.
  static Future<String> generateEmployeeRequirementPdf(
      InquiryModel inquiry) async {
    final bytes = await buildEmployeeRequirementPdfBytes(inquiry);
    return await _saveEmployeePdfToStorage(inquiry, bytes);
  }

  static Future<String> _saveEmployeePdfToStorage(
      InquiryModel inquiry, Uint8List bytes) async {
    final leadIdClean =
        inquiry.id.trim().replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final leadPart = leadIdClean.isNotEmpty
        ? (leadIdClean.startsWith('LD') ? leadIdClean : 'LD$leadIdClean')
        : 'LD0001';

    final fileName = 'Lead_${leadPart}_Requirement.pdf';

    if (kIsWeb) {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
      return fileName;
    }

    Directory baseDir;
    try {
      baseDir = (await getDownloadsDirectory()) ??
          (await getApplicationDocumentsDirectory());
    } catch (_) {
      baseDir = await getApplicationDocumentsDirectory();
    }

    final targetFolder =
        Directory('${baseDir.path}${Platform.pathSeparator}Lead PDFs');
    if (!await targetFolder.exists()) {
      await targetFolder.create(recursive: true);
    }

    final file = File('${targetFolder.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }
}
