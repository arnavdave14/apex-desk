import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../models/inquiry_model.dart';
import '../providers/settings_provider.dart';

class PdfGenerator {
  static Future<String> generateLeadPdf(
    InquiryModel inquiry,
    CompanySettings companySettings,
  ) async {
    final pdf = pw.Document();

    final font = pw.Font.helvetica();
    final fontBold = pw.Font.helveticaBold();

    final now = DateTime.now();
    final DateFormat dateFormat = DateFormat('dd MMMM yyyy');
    final invoiceNo =
        "CRP/${now.year}/${inquiry.id.length > 5 ? inquiry.id.substring(0, 5) : inquiry.id.padLeft(5, '0')}"
            .toUpperCase();

    // Dark theme colors from the image
    const darkBgColor = PdfColor.fromInt(0xFF222433);
    const lightTextColor = PdfColor.fromInt(0xFFE2E8F0);
    const primaryColor = PdfColor.fromInt(0xFF7C3AED); // Purple accent
    const tableBorderColor = PdfColor.fromInt(0xFF475569);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(0),
        build: (pw.Context context) {
          return pw.Container(
            color: darkBgColor,
            padding: const pw.EdgeInsets.all(40),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // ─── Header ───
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // Logo and Company Name
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        // Placeholder for Logo
                        pw.Container(
                          width: 40,
                          height: 40,
                          decoration: const pw.BoxDecoration(
                            color: primaryColor,
                            shape: pw.BoxShape.circle,
                          ),
                          child: pw.Center(
                            child: pw.Text(
                              "OM",
                              style: pw.TextStyle(
                                color: PdfColors.white,
                                font: fontBold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ),
                        pw.SizedBox(width: 16),
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              companySettings.companyName,
                              style: pw.TextStyle(
                                font: fontBold,
                                fontSize: 20,
                                color: PdfColors.white,
                              ),
                            ),
                            pw.SizedBox(height: 4),
                            pw.Text(
                              "Smart Solutions for Modern Workplaces",
                              style: pw.TextStyle(
                                font: font,
                                fontSize: 10,
                                color: lightTextColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    // Company Details (Top Right)
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          companySettings.companyName,
                          style: pw.TextStyle(
                            font: fontBold,
                            fontSize: 10,
                            color: PdfColors.white,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          "501, Sapphire Tower, M.P. Nagar,",
                          style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            color: lightTextColor,
                          ),
                        ),
                        pw.Text(
                          "Bhopal, Madhya Pradesh - 462011, India",
                          style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            color: lightTextColor,
                          ),
                        ),
                        pw.Text(
                          "Phone: +91 9112233445",
                          style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            color: lightTextColor,
                          ),
                        ),
                        pw.Text(
                          "Email: info@officemanager.com",
                          style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            color: lightTextColor,
                          ),
                        ),
                        pw.Text(
                          "Website: www.officemanager.com",
                          style: pw.TextStyle(
                            font: font,
                            fontSize: 9,
                            color: lightTextColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 20),
                pw.Divider(color: primaryColor, thickness: 1.5),
                pw.SizedBox(height: 20),

                // Title
                pw.Center(
                  child: pw.Text(
                    "CUSTOMER REQUIREMENT PAPER",
                    style: pw.TextStyle(
                      font: fontBold,
                      fontSize: 16,
                      color: PdfColors.white,
                    ),
                  ),
                ),
                pw.SizedBox(height: 24),

                // ─── Details Table ───
                pw.Table(
                  border: pw.TableBorder.all(color: tableBorderColor, width: 1),
                  children: [
                    _buildTableRow(
                      "CRP No.",
                      invoiceNo,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Date",
                      dateFormat.format(now),
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Customer Name",
                      inquiry.clientName,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Project Name",
                      inquiry.projectName.isNotEmpty ? inquiry.projectName : inquiry.details,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Phone(s)",
                      inquiry.contacts.isNotEmpty
                          ? inquiry.contacts
                              .map((c) => "${c.phoneNumber}${c.isPrimary ? ' (Primary)' : ''}")
                              .join(", ")
                          : inquiry.clientPhone,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Email",
                      inquiry.clientEmail,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Source",
                      inquiry.source ?? "Direct",
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Status",
                      inquiry.status,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Assigned To",
                      inquiry.assignedEmployeeName ?? "Admin",
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                    _buildTableRow(
                      "Initial Inquiry",
                      inquiry.details,
                      font,
                      fontBold,
                      lightTextColor,
                    ),
                  ],
                ),
                pw.SizedBox(height: 32),

                // ─── Requirements Section ───
                pw.Text(
                  "1. Customer Requirements",
                  style: pw.TextStyle(
                    font: fontBold,
                    fontSize: 14,
                    color: primaryColor,
                  ),
                ),
                pw.SizedBox(height: 16),

                // Parse requirements and show them
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 24),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: _buildRequirementsList(
                      inquiry.requirements ??
                          "No specific requirements mentioned.",
                      font,
                      lightTextColor,
                    ),
                  ),
                ),

                pw.Spacer(),

                pw.Divider(color: primaryColor, thickness: 1),
                pw.SizedBox(height: 12),
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        "Thank you for choosing ${companySettings.companyName}.",
                        style: pw.TextStyle(
                          font: fontBold,
                          fontSize: 10,
                          color: primaryColor,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        "This is a system generated document and does not require a signature.",
                        style: pw.TextStyle(
                          font: font,
                          fontSize: 8,
                          color: lightTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    // Save to device
    final bytes = await pdf.save();

    Directory? directory;
    if (Platform.isAndroid) {
      directory = await getApplicationDocumentsDirectory();
    } else {
      directory = await getApplicationSupportDirectory();
    }

    final sanitizedName = inquiry.clientName.replaceAll(
      RegExp(r'[^a-zA-Z0-9]'),
      '_',
    );
    final filePath = '${directory.path}/Requirement_$sanitizedName.pdf';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    return filePath;
  }

  static pw.TableRow _buildTableRow(
    String label,
    String value,
    pw.Font font,
    pw.Font fontBold,
    PdfColor textColor,
  ) {
    return pw.TableRow(
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          color: PdfColor.fromInt(
            0xFF2D3748,
          ), // Slightly lighter dark for headers
          child: pw.Text(
            label,
            style: pw.TextStyle(
              font: fontBold,
              fontSize: 10,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          child: pw.Text(
            value,
            style: pw.TextStyle(font: font, fontSize: 10, color: textColor),
          ),
        ),
      ],
    );
  }

  static List<pw.Widget> _buildRequirementsList(
    String text,
    pw.Font font,
    PdfColor textColor,
  ) {
    // Clean string by removing UI bullets like '>' or '-' or Unicode arrows
    final safeText = text.replaceAll('❯', '').replaceAll('>', '');
    final lines = safeText.split('\n');
    return lines.where((line) => line.trim().isNotEmpty).map((line) {
      String cleanLine = line.trim();
      if (cleanLine.startsWith('-')) {
        cleanLine = cleanLine.substring(1).trim();
      }
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              "•  ",
              style: pw.TextStyle(font: font, fontSize: 12, color: textColor),
            ),
            pw.Expanded(
              child: pw.Text(
                cleanLine,
                style: pw.TextStyle(font: font, fontSize: 11, color: textColor),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }
}
