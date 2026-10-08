import 'package:shared_preferences/shared_preferences.dart';

class WhatsAppTemplateService {
  static const String documentCardKey = 'document_card_whatsapp_default_message';
  static const String ledgerKey = 'ledger_whatsapp_default_message';

  static const String fallbackDocumentCardTemplate =
      'प्रिय ग्राहक {clientName},\n\n'
      'यह एक अनुस्मारक (Reminder) है कि आपके धर्मकांटे का Weighbridge Verification Certificate (धर्मकांटा सत्यापन प्रमाण पत्र) {dueDate}{daysText} को नवीनीकरण (Renewal) के लिए देय है।\n\n'
      'सुचारू संचालन और समय पर नवीनीकरण के लिए कृपया समय रहते आवश्यक प्रक्रिया पूर्ण कराएं।\n\n'
      'Thank you,\n\n'
      'SANJEEV JOSHI -  85608-61975\n'
      'DEVI LAL JOSHI - 98298-36235\n'
      'JOSHI SCALES';

  static const String fallbackLedgerDueTemplate =
      'Namaste {clientName} ji, aapke Kanta / Weighbridge khate ka kul baaki ₹{balance} hai. Kripya payment clear karein. - Sanjeev Joshi';

  static const String fallbackLedgerClearTemplate =
      'Namaste {clientName} ji, aapke Kanta / Weighbridge khate ka hisab clear hai. - Sanjeev Joshi';

  /// Returns the saved Document Card WhatsApp default message template or the built-in fallback.
  static Future<String> getDocumentTemplate() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(documentCardKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    return fallbackDocumentCardTemplate;
  }

  /// Saves the Document Card WhatsApp default message template independently.
  static Future<void> saveDocumentTemplate(String message) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(documentCardKey, message);
  }

  /// Returns the saved Ledger WhatsApp default message template or the built-in fallback.
  static Future<String> getLedgerTemplate({bool isDue = true}) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(ledgerKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    return isDue ? fallbackLedgerDueTemplate : fallbackLedgerClearTemplate;
  }

  /// Saves the Ledger WhatsApp default message template independently.
  static Future<void> saveLedgerTemplate(String message) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ledgerKey, message);
  }

  /// Replaces template placeholders with actual runtime document values.
  static String formatDocumentTemplate(
    String template, {
    required String clientName,
    String? dueDate,
    String? daysText,
  }) {
    var result = template;
    if (result.contains('{clientName}')) {
      result = result.replaceAll('{clientName}', clientName);
    } else {
      result = result.replaceFirst(
        RegExp(r'प्रिय ग्राहक\s+[^,\n]+'),
        'प्रिय ग्राहक $clientName',
      );
    }
    result = result.replaceAll('{dueDate}', dueDate ?? 'निकटतम तिथि');
    result = result.replaceAll('{daysText}', daysText ?? '');
    return result;
  }

  /// Replaces template placeholders with actual runtime ledger values.
  static String formatLedgerTemplate(
    String template, {
    required String clientName,
    required String balance,
  }) {
    var result = template;
    result = result.replaceAll('{clientName}', clientName);
    result = result.replaceAll('{balance}', balance);
    return result;
  }
}
