import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/document_model.dart';
import 'api_config.dart';
import 'auth_service.dart';

class DocumentService {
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

  Future<Map<String, String>> _getHeaders({bool isJson = true}) async {
    final token = await _getToken();
    final headers = <String, String>{};
    if (isJson) {
      headers['Content-Type'] = 'application/json';
    }
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  // ─── Document Types ───────────────────────────────────────────

  Future<List<DocumentTypeModel>> getDocumentTypes() async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List list = jsonDecode(response.body);
        return list.map((item) => DocumentTypeModel.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('DocumentService.getDocumentTypes error: $e');
    }
    return [];
  }

  Future<DocumentTypeModel?> createDocumentType({
    required String name,
    required String code,
    String? description,
    String icon = 'fileText',
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types');
      final headers = await _getHeaders();
      final body = jsonEncode({
        'name': name,
        'code': code,
        'description': description,
        'icon': icon,
        'is_active': true,
      });

      final response = await http.post(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return DocumentTypeModel.fromJson(data['type']);
      }
    } catch (e) {
      debugPrint('DocumentService.createDocumentType error: $e');
    }
    return null;
  }

  Future<bool> updateDocumentType({
    required int typeId,
    String? name,
    String? code,
    String? description,
    String? icon,
    bool? isActive,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types/$typeId');
      final headers = await _getHeaders();
      final body = jsonEncode({
        if (name != null) 'name': name,
        if (code != null) 'code': code,
        if (description != null) 'description': description,
        if (icon != null) 'icon': icon,
        if (isActive != null) 'is_active': isActive,
      });

      final response = await http.put(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.updateDocumentType error: $e');
      return false;
    }
  }

  Future<bool> deleteDocumentType(int typeId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types/$typeId');
      final headers = await _getHeaders();
      final response = await http.delete(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.deleteDocumentType error: $e');
      return false;
    }
  }

  // ─── Extraction Fields ────────────────────────────────────────

  Future<List<ExtractionFieldModel>> getExtractionFields(int typeId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types/$typeId/fields');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final List list = jsonDecode(response.body);
        return list.map((item) => ExtractionFieldModel.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('DocumentService.getExtractionFields error: $e');
    }
    return [];
  }

  Future<ExtractionFieldModel?> createExtractionField({
    required int typeId,
    required String fieldKey,
    required String fieldLabel,
    String fieldType = 'text',
    String? descriptionHint,
    bool isRequired = false,
    bool isSearchable = true,
    int displayOrder = 0,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/types/$typeId/fields');
      final headers = await _getHeaders();
      final body = jsonEncode({
        'field_key': fieldKey,
        'field_label': fieldLabel,
        'field_type': fieldType,
        'description_hint': descriptionHint,
        'is_required': isRequired,
        'is_searchable': isSearchable,
        'display_order': displayOrder,
      });

      final response = await http.post(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return ExtractionFieldModel.fromJson(data['field']);
      }
    } catch (e) {
      debugPrint('DocumentService.createExtractionField error: $e');
    }
    return null;
  }

  Future<bool> updateExtractionField({
    required int fieldId,
    String? fieldLabel,
    String? fieldType,
    String? descriptionHint,
    bool? isRequired,
    bool? isSearchable,
    int? displayOrder,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/fields/$fieldId');
      final headers = await _getHeaders();
      final body = jsonEncode({
        if (fieldLabel != null) 'field_label': fieldLabel,
        if (fieldType != null) 'field_type': fieldType,
        if (descriptionHint != null) 'description_hint': descriptionHint,
        if (isRequired != null) 'is_required': isRequired,
        if (isSearchable != null) 'is_searchable': isSearchable,
        if (displayOrder != null) 'display_order': displayOrder,
      });

      final response = await http.put(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.updateExtractionField error: $e');
      return false;
    }
  }

  Future<bool> deleteExtractionField(int fieldId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/fields/$fieldId');
      final headers = await _getHeaders();
      final response = await http.delete(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.deleteExtractionField error: $e');
      return false;
    }
  }

  // ─── Documents Upload & Listing ───────────────────────────────

  Future<ProjectDocumentModel?> uploadDocument({
    required Uint8List fileBytes,
    required String filename,
    int? projectId,
    int? documentTypeId,
    String? title,
  }) async {
    try {
      final token = await _getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/documents/upload');
      final request = http.MultipartRequest('POST', uri);

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      if (projectId != null) {
        request.fields['project_id'] = projectId.toString();
      }
      if (documentTypeId != null) {
        request.fields['document_type_id'] = documentTypeId.toString();
      }
      if (title != null && title.isNotEmpty) {
        request.fields['title'] = title;
      }

      request.files.add(
        http.MultipartFile.fromBytes('file', fileBytes, filename: filename),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data);
      } else {
        debugPrint('DocumentService.uploadDocument failed: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('DocumentService.uploadDocument exception: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>> getDocuments({
    int? projectId,
    int? documentTypeId,
    String? status,
    bool? isPending,
    String? search,
    String? dateType,
    int? month,
    int? year,
    String? dateFrom,
    String? dateTo,
    int? expiringDays,
    int? uploadedById,
    String? uploadedBy,
    String? sortBy,
    String? sortOrder,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final queryParams = <String, String>{
        'limit': limit.toString(),
        'offset': offset.toString(),
      };
      if (projectId != null) queryParams['project_id'] = projectId.toString();
      if (documentTypeId != null) queryParams['document_type_id'] = documentTypeId.toString();
      if (status != null && status.isNotEmpty && status.toLowerCase() != 'all') {
        queryParams['status'] = status;
      }
      if (isPending != null) queryParams['is_pending'] = isPending.toString();
      if (search != null && search.isNotEmpty) queryParams['search'] = search;
      if (dateType != null && dateType.isNotEmpty) queryParams['date_type'] = dateType;
      if (month != null) queryParams['month'] = month.toString();
      if (year != null) queryParams['year'] = year.toString();
      if (dateFrom != null && dateFrom.isNotEmpty) queryParams['date_from'] = dateFrom;
      if (dateTo != null && dateTo.isNotEmpty) queryParams['date_to'] = dateTo;
      if (expiringDays != null) queryParams['expiring_days'] = expiringDays.toString();
      if (uploadedById != null) queryParams['uploaded_by_id'] = uploadedById.toString();
      if (uploadedBy != null && uploadedBy.isNotEmpty) queryParams['uploaded_by'] = uploadedBy;
      if (sortBy != null && sortBy.isNotEmpty) queryParams['sort_by'] = sortBy;
      if (sortOrder != null && sortOrder.isNotEmpty) queryParams['sort_order'] = sortOrder;

      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents').replace(queryParameters: queryParams);
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List rawItems = data['items'] ?? [];
        final items = rawItems.map((item) => ProjectDocumentModel.fromJson(item)).toList();
        return {
          'total': data['total'] ?? items.length,
          'filtered_total': data['filtered_total'] ?? items.length,
          'limit': data['limit'] ?? limit,
          'offset': data['offset'] ?? offset,
          'items': items,
        };
      }
    } catch (e) {
      debugPrint('DocumentService.getDocuments error: $e');
    }
    return {'total': 0, 'filtered_total': 0, 'limit': limit, 'offset': offset, 'items': <ProjectDocumentModel>[]};
  }

  Future<List<int>> getFilteredDocumentIds({
    int? projectId,
    int? documentTypeId,
    String? status,
    bool? isPending,
    String? search,
    String? dateType,
    int? month,
    int? year,
    String? dateFrom,
    String? dateTo,
    int? expiringDays,
    int? uploadedById,
    String? uploadedBy,
    String? sortBy,
    String? sortOrder,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (projectId != null) queryParams['project_id'] = projectId.toString();
      if (documentTypeId != null) queryParams['document_type_id'] = documentTypeId.toString();
      if (status != null && status.isNotEmpty && status.toLowerCase() != 'all') {
        queryParams['status'] = status;
      }
      if (isPending != null) queryParams['is_pending'] = isPending.toString();
      if (search != null && search.isNotEmpty) queryParams['search'] = search;
      if (dateType != null && dateType.isNotEmpty) queryParams['date_type'] = dateType;
      if (month != null) queryParams['month'] = month.toString();
      if (year != null) queryParams['year'] = year.toString();
      if (dateFrom != null && dateFrom.isNotEmpty) queryParams['date_from'] = dateFrom;
      if (dateTo != null && dateTo.isNotEmpty) queryParams['date_to'] = dateTo;
      if (expiringDays != null) queryParams['expiring_days'] = expiringDays.toString();
      if (uploadedById != null) queryParams['uploaded_by_id'] = uploadedById.toString();
      if (uploadedBy != null && uploadedBy.isNotEmpty) queryParams['uploaded_by'] = uploadedBy;
      if (sortBy != null && sortBy.isNotEmpty) queryParams['sort_by'] = sortBy;
      if (sortOrder != null && sortOrder.isNotEmpty) queryParams['sort_order'] = sortOrder;

      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/ids').replace(queryParameters: queryParams);
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List ids = data['ids'] ?? [];
        return ids.map((id) => (id as num).toInt()).toList();
      }
    } catch (e) {
      debugPrint('DocumentService.getFilteredDocumentIds error: $e');
    }
    return [];
  }

  Future<ProjectDocumentModel?> togglePending(int docId, {bool? isPending}) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/toggle-pending');
      final headers = await _getHeaders();
      final body = isPending != null ? jsonEncode({'is_pending': isPending}) : null;
      final response = await http.patch(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data['document']);
      }
    } catch (e) {
      debugPrint('DocumentService.togglePending error: $e');
    }
    return null;
  }

  Future<ProjectDocumentModel?> getDocumentDetails(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data);
      }
    } catch (e) {
      debugPrint('DocumentService.getDocumentDetails error: $e');
    }
    return null;
  }

  Future<ProjectDocumentModel?> updateDocumentData({
    required int docId,
    String? title,
    int? documentTypeId,
    required Map<String, dynamic> extractedData,
    String? status,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/data');
      final headers = await _getHeaders();
      final body = jsonEncode({
        if (title != null) 'title': title,
        if (documentTypeId != null) 'document_type_id': documentTypeId,
        if (status != null) 'status': status,
        'extracted_data': extractedData,
      });

      final response = await http.patch(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data['document']);
      }
    } catch (e) {
      debugPrint('DocumentService.updateDocumentData error: $e');
    }
    return null;
  }

  Future<ProjectDocumentModel?> replaceDocument({
    required int docId,
    required Uint8List fileBytes,
    required String filename,
  }) async {
    try {
      final token = await _getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/replace');
      final request = http.MultipartRequest('POST', uri);

      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }

      request.files.add(
        http.MultipartFile.fromBytes('file', fileBytes, filename: filename),
      );

      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data['document']);
      }
    } catch (e) {
      debugPrint('DocumentService.replaceDocument error: $e');
    }
    return null;
  }

  Future<ProjectDocumentModel?> retryExtraction(int docId) async {
    return reprocessDocument(docId);
  }

  Future<ProjectDocumentModel?> reprocessDocument(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/reprocess');
      final headers = await _getHeaders();
      final response = await http.post(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return ProjectDocumentModel.fromJson(data['document']);
      }
    } catch (e) {
      debugPrint('DocumentService.reprocessDocument error: $e');
    }
    return null;
  }

  Future<Uint8List?> downloadDocumentBytes(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/download');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      debugPrint('DocumentService.downloadDocumentBytes error: $e');
    }
    return null;
  }

  Future<Uint8List?> downloadDocumentPreviewBytes(int docId, {int page = 0}) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/preview?page=$page');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return response.bodyBytes;
      }
    } catch (e) {
      debugPrint('DocumentService.downloadDocumentPreviewBytes error: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> getDocumentOcrWords(int docId, {int page = 0}) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/ocr-words?page=$page');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      debugPrint('DocumentService.getDocumentOcrWords error: $e');
    }
    return null;
  }

  Future<int> getDocumentPageCount(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/page-count');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['page_count'] ?? 1;
      }
    } catch (e) {
      debugPrint('DocumentService.getDocumentPageCount error: $e');
    }
    return 1;
  }

  Future<bool> deleteDocument(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId');
      final headers = await _getHeaders();
      final response = await http.delete(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.deleteDocument error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> bulkDeleteDocuments(List<int> documentIds) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/bulk-delete');
      final headers = await _getHeaders();
      final body = jsonEncode({'document_ids': documentIds});
      final response = await http.post(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return {
          'deleted_count': (data['deleted_count'] as num?)?.toInt() ?? 0,
          'deleted_ids': (data['deleted_ids'] as List?)?.map((e) => (e as num).toInt()).toList() ?? <int>[],
          'skipped_active_ids': (data['skipped_active_ids'] as List?)?.map((e) => (e as num).toInt()).toList() ?? <int>[],
        };
      }
    } catch (e) {
      debugPrint('DocumentService.bulkDeleteDocuments error: $e');
    }
    return {'deleted_count': 0, 'deleted_ids': <int>[], 'skipped_active_ids': <int>[]};
  }

  // ─── AI Engine Configuration ───────────────────────────────────

  Future<AiConfigModel?> getAiConfig() async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/settings/ai-config');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return AiConfigModel.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      debugPrint('DocumentService.getAiConfig error: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> updateAiConfig(String apiKey) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/settings/ai-config');
      final headers = await _getHeaders();
      final body = jsonEncode({'api_key': apiKey});
      final response = await http.post(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      debugPrint('DocumentService.updateAiConfig error: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> testAiConnection() async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/settings/ai-test');
      final headers = await _getHeaders();
      final response = await http.post(url, headers: headers);
      ApiConfig.checkRevokedSession(response);
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
    } catch (e) {
      debugPrint('DocumentService.testAiConnection error: $e');
    }
    return null;
  }

  // ─── Follow-Up Management ─────────────────────────────────────

  Future<List<DocumentFollowupModel>> getFollowups(int docId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/followups');
      final headers = await _getHeaders();
      final response = await http.get(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List rawItems = data['items'] ?? [];
        return rawItems.map((item) => DocumentFollowupModel.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('DocumentService.getFollowups error: $e');
    }
    return [];
  }

  Future<DocumentFollowupModel?> createFollowup(
    int docId, {
    required String clientResponse,
    required DateTime followupDate,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/followups');
      final headers = await _getHeaders();
      final body = jsonEncode({
        'client_response': clientResponse.trim(),
        'followup_date': followupDate.toUtc().toIso8601String(),
      });
      final response = await http.post(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return DocumentFollowupModel.fromJson(data['followup']);
      }
    } catch (e) {
      debugPrint('DocumentService.createFollowup error: $e');
    }
    return null;
  }

  Future<DocumentFollowupModel?> updateFollowup(
    int docId,
    int followupId, {
    required String clientResponse,
    required DateTime followupDate,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/followups/$followupId');
      final headers = await _getHeaders();
      final body = jsonEncode({
        'client_response': clientResponse.trim(),
        'followup_date': followupDate.toUtc().toIso8601String(),
      });
      final response = await http.put(url, headers: headers, body: body);
      ApiConfig.checkRevokedSession(response);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return DocumentFollowupModel.fromJson(data['followup']);
      }
    } catch (e) {
      debugPrint('DocumentService.updateFollowup error: $e');
    }
    return null;
  }

  Future<bool> deleteFollowup(int docId, int followupId) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/api/documents/$docId/followups/$followupId');
      final headers = await _getHeaders();
      final response = await http.delete(url, headers: headers);
      ApiConfig.checkRevokedSession(response);

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('DocumentService.deleteFollowup error: $e');
    }
    return false;
  }
}
