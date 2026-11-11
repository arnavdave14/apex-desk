import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/settings_provider.dart';
import 'api_client.dart';

class WhatsAppTemplateService {
  static const String documentCardKey = 'document_card_whatsapp_default_message';
  static const String ledgerKey = 'ledger_whatsapp_default_message';

  static const String fallbackDocumentCardTemplate =
      'प्रिय ग्राहक {clientName},\n\n'
      'यह एक अनुस्मारक (Reminder) है कि आपका सत्यापन प्रमाण पत्र (Verification Certificate) {dueDate}{daysText} को नवीनीकरण (Renewal) के लिए देय है।\n\n'
      'सुचारू संचालन और समय पर नवीनीकरण के लिए कृपया समय रहते आवश्यक प्रक्रिया पूर्ण कराएं।\n\n'
      'Thank you,\n\n'
      '{companySignature}';

  static const String fallbackLedgerDueTemplate =
      'Namaste {clientName} ji, aapke khate ka kul baaki ₹{balance} hai. Kripya payment clear karein. - {companyName}';

  static const String fallbackLedgerClearTemplate =
      'Namaste {clientName} ji, aapke khate ka hisab clear hai. - {companyName}';

  static String _buildCompanySignature(CompanySettings? settings) {
    final name = settings?.displayCompanyName ?? 'ApexDesk';
    final phone = settings?.supportPhone.trim() ?? '';
    return phone.isNotEmpty ? '$name\n$phone' : name;
  }

  static Future<String?> _fetchBackendSetting(String key) async {
    try {
      final token = await ApiClient.instance.getToken();
      if (token == null) return null;
      final resp = await ApiClient.instance.get('/core/app-settings/$key');
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map && decoded['value'] != null) {
          final val = decoded['value'].toString();
          if (val.trim().isNotEmpty) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(key, val);
            return val;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _saveBackendSetting(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
    try {
      final token = await ApiClient.instance.getToken();
      if (token != null) {
        await ApiClient.instance.put(
          '/core/app-settings/$key',
          body: {'key': key, 'value': value},
        );
      }
    } catch (_) {}
  }

  /// Returns the saved Document Card WhatsApp default message template from PostgreSQL (with local cache fallback).
  static Future<String> getDocumentTemplate({
    CompanySettings? companySettings,
  }) async {
    final remote = await _fetchBackendSetting(documentCardKey);
    if (remote != null) return remote;

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(documentCardKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    return formatDocumentTemplate(
      fallbackDocumentCardTemplate,
      clientName: '{clientName}',
      dueDate: '{dueDate}',
      daysText: '{daysText}',
      companySettings: companySettings,
    );
  }

  /// Saves the Document Card WhatsApp default message template to PostgreSQL and local cache.
  static Future<void> saveDocumentTemplate(String message) async {
    await _saveBackendSetting(documentCardKey, message);
  }

  /// Returns the saved Ledger WhatsApp default message template from PostgreSQL (with local cache fallback).
  static Future<String> getLedgerTemplate({
    bool isDue = true,
    CompanySettings? companySettings,
  }) async {
    final remote = await _fetchBackendSetting(ledgerKey);
    if (remote != null) return remote;

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(ledgerKey);
    if (saved != null && saved.trim().isNotEmpty) {
      return saved;
    }
    final raw = isDue ? fallbackLedgerDueTemplate : fallbackLedgerClearTemplate;
    return companySettings == null
        ? raw
        : raw.replaceAll('{companyName}', companySettings.displayCompanyName);
  }

  /// Saves the Ledger WhatsApp default message template to PostgreSQL and local cache.
  static Future<void> saveLedgerTemplate(String message) async {
    await _saveBackendSetting(ledgerKey, message);
  }

  /// Replaces template placeholders with actual runtime document values.
  static String formatDocumentTemplate(
    String template, {
    required String clientName,
    String? dueDate,
    String? daysText,
    CompanySettings? companySettings,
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
    result = result.replaceAll(
      '{companySignature}',
      _buildCompanySignature(companySettings),
    );
    result = result.replaceAll(
      '{companyName}',
      companySettings?.displayCompanyName ?? 'ApexDesk',
    );
    result = result.replaceAll(
      '{supportPhone}',
      companySettings?.supportPhone.trim() ?? '',
    );
    return result;
  }

  /// Replaces template placeholders with actual runtime ledger values.
  static String formatLedgerTemplate(
    String template, {
    required String clientName,
    required String balance,
    CompanySettings? companySettings,
  }) {
    var result = template;
    result = result.replaceAll('{clientName}', clientName);
    result = result.replaceAll('{balance}', balance);
    result = result.replaceAll(
      '{companyName}',
      companySettings?.displayCompanyName ?? 'ApexDesk',
    );
    return result;
  }
}
