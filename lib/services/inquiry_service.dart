import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../models/inquiry_model.dart';
import '../mock/demo_inquiries.dart';
import '../services/api_config.dart';

import '../services/auth_service.dart';

class InquiryService {
  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      final authService = AuthService();
      await authService.autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return token;
  }

  Map<String, String> _authHeaders(String token) => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  String _cleanId(String id) {
    final digits = id.replaceAll(RegExp(r'[^\d]'), '');
    return digits.isNotEmpty ? digits : id;
  }


  // ─────────────────────────────────────────────────────────────
  // Fetch all inquiries
  // ─────────────────────────────────────────────────────────────
  Future<List<InquiryModel>> fetchInquiries() async {
    try {
      final token = await _getToken();
      if (token == null) return DemoInquiriesData.inquiries;
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        final list = data.map((json) => InquiryModel.fromApi(json)).toList();
        if (list.isEmpty) {
          return DemoInquiriesData.inquiries;
        }
        return list;
      }
    } catch (e) {
      debugPrint('InquiryService.fetchInquiries error: $e');
    }
    return DemoInquiriesData.inquiries;
  }

  // ─────────────────────────────────────────────────────────────
  // Create inquiry
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> createInquiry(InquiryModel inquiry, {List<String>? extraPhones}) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries'),
        headers: _authHeaders(token),
        body: jsonEncode(inquiry.toCreateJson(extraPhones: extraPhones)),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 201) {
        return InquiryModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Create failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.createInquiry error: $e');
      rethrow;
    }
  }

  // Alias
  Future<void> addInquiry(InquiryModel inquiry) async => await createInquiry(inquiry);

  // ─────────────────────────────────────────────────────────────
  // Update inquiry fields
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> updateInquiry(String id, Map<String, dynamic> data) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}'),
        headers: _authHeaders(token),
        body: jsonEncode(data),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return InquiryModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Update failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.updateInquiry error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Update status (Confirm / any status change)
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> updateInquiryStatus(String id, String newStatus) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}/status'),
        headers: _authHeaders(token),
        body: jsonEncode({'status': newStatus}),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return InquiryModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Status update failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.updateInquiryStatus error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Toggle Employee Visibility (Admin Only)
  // ─────────────────────────────────────────────────────────────
  Future<bool> toggleVisibility(String id, bool isVisible) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.patch(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}/visibility'),
        headers: _authHeaders(token),
        body: jsonEncode({'is_visible_to_employee': isVisible}),
      );
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('InquiryService.toggleVisibility error: $e');
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Confirm inquiry (shortcut for status = Confirmed)
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> confirmInquiry(String id) async {
    return updateInquiryStatus(id, 'Confirmed');
  }

  // ─────────────────────────────────────────────────────────────
  // Request Project Conversion (Employee / Sales)
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> requestConversion(String id, {String? notes, double? quotedBudget}) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}/request-conversion'),
        headers: _authHeaders(token),
        body: jsonEncode({
          'notes': notes,
          'quoted_budget': quotedBudget ?? 0.0,
        }),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return InquiryModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Request conversion failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.requestConversion error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Reject Project Conversion (Admin Only)
  // ─────────────────────────────────────────────────────────────
  Future<InquiryModel?> rejectConversion(String id, {required String reason}) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}/reject-conversion'),
        headers: _authHeaders(token),
        body: jsonEncode({'reason': reason}),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return InquiryModel.fromApi(jsonDecode(response.body));
      }
      throw Exception('Reject conversion failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.rejectConversion error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Delete inquiry
  // ─────────────────────────────────────────────────────────────
  Future<void> deleteInquiry(String id) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(id)}'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode != 200) {
        throw Exception('Delete failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('InquiryService.deleteInquiry error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Follow-ups
  // ─────────────────────────────────────────────────────────────
  Future<List<LeadFollowup>> getFollowUps(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/followups'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => LeadFollowup.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('InquiryService.getFollowUps error: $e');
    }
    return [];
  }

  Future<LeadFollowup?> addFollowUp(
    String inquiryId,
    String note, {
    DateTime? followupDate,
    String followupType = 'Call',
    bool isCompleted = false,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final body = <String, dynamic>{
        'note': note,
        'followup_type': followupType,
        'is_completed': isCompleted,
      };
      if (followupDate != null) {
        body['followup_date'] = followupDate.toIso8601String();
      }
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/followups'),
        headers: _authHeaders(token),
        body: jsonEncode(body),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 201) {
        return LeadFollowup.fromJson(jsonDecode(response.body));
      }
      throw Exception('Add follow-up failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.addFollowUp error: $e');
      rethrow;
    }
  }

  Future<LeadFollowup?> updateFollowUp(
    String inquiryId,
    int followupId,
    String note, {
    DateTime? followupDate,
    String followupType = 'Call',
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final body = <String, dynamic>{
        'note': note,
        'followup_type': followupType,
      };
      if (followupDate != null) {
        body['followup_date'] = followupDate.toIso8601String();
      }
      final response = await http.put(
        Uri.parse(
            '${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/followups/$followupId'),
        headers: _authHeaders(token),
        body: jsonEncode(body),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return LeadFollowup.fromJson(jsonDecode(response.body));
      }
      throw Exception(
          'Update follow-up failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.updateFollowUp error: $e');
      rethrow;
    }
  }

  Future<void> deleteFollowUp(String inquiryId, int followupId) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.delete(
        Uri.parse(
            '${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/followups/$followupId'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode != 200) {
        throw Exception(
            'Delete follow-up failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('InquiryService.deleteFollowUp error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Convert Lead to Project
  // ─────────────────────────────────────────────────────────────
  Future<Map<String, dynamic>?> convertLeadToProject(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final cleanId = inquiryId.replaceAll(RegExp(r'[^\d]'), '');
      final targetId = cleanId.isNotEmpty ? cleanId : inquiryId;
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/$targetId/convert'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      final err = jsonDecode(response.body);
      throw Exception(err['detail'] ?? 'Conversion failed');
    } catch (e) {
      debugPrint('InquiryService.convertLeadToProject error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Lead Documents
  // ─────────────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getLeadDocuments(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/documents'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data);
      }
    } catch (e) {
      debugPrint('InquiryService.getLeadDocuments error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>?> uploadLeadDocument(
    String inquiryId,
    String title,
    String filePath, {
    String? fileType,
    String? uploadedBy,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/documents'),
        headers: _authHeaders(token),
        body: jsonEncode({
          'title': title,
          'file_path': filePath,
          'file_type': fileType ?? 'PDF',
          'uploaded_by': uploadedBy ?? 'User',
        }),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('InquiryService.uploadLeadDocument error: $e');
      rethrow;
    }
    return null;
  }

  // ─────────────────────────────────────────────────────────────
  // Payments
  // ─────────────────────────────────────────────────────────────
  Future<List<LeadPayment>> getPayments(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/payments'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => LeadPayment.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('InquiryService.getPayments error: $e');
    }
    return [];
  }

  // ─────────────────────────────────────────────────────────────
  // Contacts
  // ─────────────────────────────────────────────────────────────
  Future<List<LeadContact>> getContacts(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) return [];
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/contacts'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((j) => LeadContact.fromJson(j)).toList();
      }
    } catch (e) {
      debugPrint('InquiryService.getContacts error: $e');
    }
    return [];
  }

  Future<LeadContact?> addContact(
    String inquiryId,
    String phoneNumber, {
    String? contactName,
    String contactType = 'Phone',
    bool isPrimary = false,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final body = {
        'contact_name': contactName,
        'phone_number': phoneNumber,
        'contact_type': contactType,
        'is_primary': isPrimary,
      };
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/contacts'),
        headers: _authHeaders(token),
        body: jsonEncode(body),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 201) {
        return LeadContact.fromJson(jsonDecode(response.body));
      }
      throw Exception('Add contact failed: ${response.statusCode} ${response.body}');
    } catch (e) {
      debugPrint('InquiryService.addContact error: $e');
      rethrow;
    }
  }

  Future<void> deleteContact(String inquiryId, int contactId) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.delete(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/contacts/$contactId'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode != 200) {
        throw Exception('Delete contact failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('InquiryService.deleteContact error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // WhatsApp message
  // ─────────────────────────────────────────────────────────────
  Future<LeadWhatsAppMessage?> getWhatsAppMessage(String inquiryId) async {
    try {
      final token = await _getToken();
      if (token == null) return null;
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/whatsapp-message'),
        headers: _authHeaders(token),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data == null) return null;
        return LeadWhatsAppMessage.fromJson(data);
      }
    } catch (e) {
      debugPrint('InquiryService.getWhatsAppMessage error: $e');
    }
    return null;
  }

  Future<LeadWhatsAppMessage?> saveWhatsAppMessage(
    String inquiryId,
    String messageTemplate, {
    String? attachmentUrl,
    String? attachmentName,
  }) async {
    try {
      final token = await _getToken();
      if (token == null) throw Exception('Not authenticated');
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/core/inquiries/${_cleanId(inquiryId)}/whatsapp-message'),
        headers: _authHeaders(token),
        body: jsonEncode({
          'message_template': messageTemplate,
          'attachment_url': attachmentUrl,
          'attachment_name': attachmentName,
        }),
      );
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return LeadWhatsAppMessage.fromJson(jsonDecode(response.body));
      }
      throw Exception('Save WhatsApp message failed: ${response.statusCode}');
    } catch (e) {
      debugPrint('InquiryService.saveWhatsAppMessage error: $e');
      rethrow;
    }
  }

  // ─────────────────────────────────────────────────────────────
  // Template variable replacement
  // ─────────────────────────────────────────────────────────────
  String resolveTemplate(String template, InquiryModel lead) {
    return template
        .replaceAll('{{name}}', lead.clientName)
        .replaceAll('{{phone}}', lead.clientPhone)
        .replaceAll('{{email}}', lead.clientEmail)
        .replaceAll('{{requirements}}', lead.requirements ?? '')
        .replaceAll('{{source}}', lead.source ?? '')
        .replaceAll('{{status}}', lead.status)
        .replaceAll('{{company}}', lead.clientName); // fallback
  }
}
