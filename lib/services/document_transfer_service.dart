import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_service.dart';

class ImportValidationResult {
  final bool isValid;
  final String sessionToken;
  final int totalDocuments;
  final int totalFiles;
  final int newCount;
  final int existingCount;
  final int conflictCount;
  final String errorMessage;

  ImportValidationResult({
    required this.isValid,
    this.sessionToken = '',
    this.totalDocuments = 0,
    this.totalFiles = 0,
    this.newCount = 0,
    this.existingCount = 0,
    this.conflictCount = 0,
    this.errorMessage = '',
  });
}

class ImportExecutionResult {
  final bool success;
  final int importedCount;
  final int skippedCount;
  final int conflictCount;
  final int filesCopiedCount;
  final String backupPath;
  final String errorMessage;

  ImportExecutionResult({
    required this.success,
    this.importedCount = 0,
    this.skippedCount = 0,
    this.conflictCount = 0,
    this.filesCopiedCount = 0,
    this.backupPath = '',
    this.errorMessage = '',
  });
}

class DocumentTransferService {
  static final DocumentTransferService instance = DocumentTransferService._internal();
  DocumentTransferService._internal();

  Future<Map<String, String>> _authHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    String? token = prefs.getString('jwt_token');
    if (token == null || token.isEmpty) {
      final authService = AuthService();
      await authService.autoAuthenticateDevSession();
      token = prefs.getString('jwt_token');
    }
    return {
      'Authorization': 'Bearer ${token ?? ''}',
    };
  }

  /// Exports all Document Section data & physical files into a .apexdata package
  Future<bool> exportData({required String savePath}) async {
    try {
      final headers = await _authHeaders();
      final url = Uri.parse('$apiBaseUrl/api/documents/export-data');
      final response = await http.post(url, headers: headers);

      if (response.statusCode == 200) {
        final file = File(savePath);
        await file.writeAsBytes(response.bodyBytes);
        return true;
      } else {
        debugPrint("Export failed with status: ${response.statusCode}");
        return false;
      }
    } catch (e) {
      debugPrint("Export exception: $e");
      return false;
    }
  }

  /// Validates an uploaded .apexdata file package
  Future<ImportValidationResult> validateImport(String filePath) async {
    try {
      final headers = await _authHeaders();
      final url = Uri.parse('$apiBaseUrl/api/documents/import-data/validate');
      final request = http.MultipartRequest('POST', url);
      request.headers.addAll(headers);

      request.files.add(await http.MultipartFile.fromPath(
        'file',
        filePath,
        filename: 'package.apexdata',
      ));

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        return ImportValidationResult(
          isValid: true,
          sessionToken: data['session_token'] ?? '',
          totalDocuments: data['total_documents'] ?? 0,
          totalFiles: data['total_files'] ?? 0,
          newCount: data['new_count'] ?? 0,
          existingCount: data['existing_count'] ?? 0,
          conflictCount: data['conflict_count'] ?? 0,
        );
      } else {
        final Map<String, dynamic> errData = json.decode(response.body);
        return ImportValidationResult(
          isValid: false,
          errorMessage: errData['detail'] ?? "Package validation failed.",
        );
      }
    } catch (e) {
      debugPrint("Validate import exception: $e");
      return ImportValidationResult(
        isValid: false,
        errorMessage: "Failed to validate package: $e",
      );
    }
  }

  /// Executes non-destructive import from a validated session
  Future<ImportExecutionResult> executeImport(String sessionToken) async {
    try {
      final headers = await _authHeaders();
      headers['Content-Type'] = 'application/json';
      final url = Uri.parse('$apiBaseUrl/api/documents/import-data/execute');
      
      final response = await http.post(
        url,
        headers: headers,
        body: json.encode({'session_token': sessionToken}),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        return ImportExecutionResult(
          success: true,
          importedCount: data['imported_count'] ?? 0,
          skippedCount: data['skipped_count'] ?? 0,
          conflictCount: data['conflict_count'] ?? 0,
          filesCopiedCount: data['files_copied_count'] ?? 0,
          backupPath: data['backup_path'] ?? '',
        );
      } else {
        final Map<String, dynamic> errData = json.decode(response.body);
        return ImportExecutionResult(
          success: false,
          errorMessage: errData['detail'] ?? "Import execution failed.",
        );
      }
    } catch (e) {
      debugPrint("Execute import exception: $e");
      return ImportExecutionResult(
        success: false,
        errorMessage: "Import execution error: $e",
      );
    }
  }
}
