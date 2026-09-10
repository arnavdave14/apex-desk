import 'dart:convert';

/// Backend se aane wale timestamps UTC mein hote hain lekin timezone info ke bina.
/// Yeh helper 'Z' suffix add karta hai taaki Dart unhe sahi UTC samjhe
/// aur .toLocal() se IST mein convert ho sake.
DateTime? _parseUtc(String? s) {
  if (s == null || s.isEmpty) return null;
  // Agar tz info already hai (Z ya +XX:XX) toh seedha parse karo
  if (s.endsWith('Z') || s.contains('+')) return DateTime.tryParse(s);
  // Naive datetime — backend ki UTC value hai, force UTC
  return DateTime.tryParse('${s}Z');
}

enum UploadStep { idle, uploading, ocr, extracting, saving, completed, failed }

extension UploadStepExt on UploadStep {
  String get label {
    switch (this) {
      case UploadStep.idle: return 'Ready';
      case UploadStep.uploading: return 'Uploading';
      case UploadStep.ocr: return 'OCR Processing';
      case UploadStep.extracting: return 'AI Extraction';
      case UploadStep.saving: return 'Saving';
      case UploadStep.completed: return 'Completed';
      case UploadStep.failed: return 'Failed';
    }
  }

  bool get isActive => this != UploadStep.idle && this != UploadStep.completed && this != UploadStep.failed;
  bool get isDone => this == UploadStep.completed;
  bool get isFailed => this == UploadStep.failed;
}

class DocumentTypeModel {
  final int id;
  final String name;
  final String code;
  final String? description;
  final String icon;
  final bool isActive;
  final int fieldsCount;
  final int docsCount;
  final int searchableFieldsCount;
  final DateTime? createdAt;

  DocumentTypeModel({
    required this.id,
    required this.name,
    required this.code,
    this.description,
    this.icon = 'fileText',
    this.isActive = true,
    this.fieldsCount = 0,
    this.docsCount = 0,
    this.searchableFieldsCount = 0,
    this.createdAt,
  });

  factory DocumentTypeModel.fromJson(Map<String, dynamic> json) {
    return DocumentTypeModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      description: json['description']?.toString(),
      icon: json['icon']?.toString() ?? 'fileText',
      isActive: json['is_active'] as bool? ?? true,
      fieldsCount: (json['fields_count'] as num?)?.toInt() ?? 0,
      docsCount: (json['docs_count'] as num?)?.toInt() ?? 0,
      searchableFieldsCount: (json['searchable_fields_count'] as num?)?.toInt() ?? 0,
      createdAt: _parseUtc(json['created_at']?.toString()),
    );
  }
}

class ExtractionFieldModel {
  final int id;
  final int documentTypeId;
  final String fieldKey;
  final String fieldLabel;
  final String fieldType; // text, number, date, datetime, currency, boolean, select, decimal
  final String? descriptionHint;
  final bool isRequired;
  final bool isSearchable;
  final int displayOrder;
  final DateTime? createdAt;

  ExtractionFieldModel({
    required this.id,
    required this.documentTypeId,
    required this.fieldKey,
    required this.fieldLabel,
    this.fieldType = 'text',
    this.descriptionHint,
    this.isRequired = false,
    this.isSearchable = true,
    this.displayOrder = 0,
    this.createdAt,
  });

  factory ExtractionFieldModel.fromJson(Map<String, dynamic> json) {
    return ExtractionFieldModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      documentTypeId: (json['document_type_id'] as num?)?.toInt() ?? 0,
      fieldKey: json['field_key']?.toString() ?? '',
      fieldLabel: json['field_label']?.toString() ?? '',
      fieldType: json['field_type']?.toString() ?? 'text',
      descriptionHint: json['description_hint']?.toString(),
      isRequired: json['is_required'] as bool? ?? false,
      isSearchable: json['is_searchable'] as bool? ?? true,
      displayOrder: (json['display_order'] as num?)?.toInt() ?? 0,
      createdAt: _parseUtc(json['created_at']?.toString()),
    );
  }

  String get typeLabel {
    switch (fieldType.toLowerCase()) {
      case 'text': return 'Text';
      case 'alphanumeric': return 'Alphanumeric';
      case 'number': return 'Number';
      case 'date': return 'Date';
      case 'time': return 'Time';
      case 'datetime': return 'Date & Time';
      case 'currency': return 'Currency';
      case 'boolean': return 'Boolean';
      case 'select': return 'Select';
      case 'decimal': return 'Decimal';
      default: return fieldType.toUpperCase();
    }
  }
}

class ProjectDocumentModel {
  final int id;
  final String docUniqueId;
  final int? documentTypeId;
  final String documentTypeName;
  final String title;
  final String originalFilename;
  final int fileSizeBytes;
  final String mimeType;
  final String status; // Processing, Completed, Needs Review, Failed
  final String? errorMessage;
  final Map<String, dynamic> extractedData;
  final Map<String, double> confidenceScores;
  final String aiProvider;
  final String rawOcrText;
  final List<ExtractionFieldModel> fieldsSchema;
  final int? uploadedById;
  final String uploadedByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  ProjectDocumentModel({
    required this.id,
    required this.docUniqueId,
    this.documentTypeId,
    this.documentTypeName = 'General',
    required this.title,
    required this.originalFilename,
    this.fileSizeBytes = 0,
    this.mimeType = 'application/pdf',
    this.status = 'Completed',
    this.errorMessage,
    this.extractedData = const {},
    this.confidenceScores = const {},
    this.aiProvider = 'Local High-Precision OCR',
    this.rawOcrText = '',
    this.fieldsSchema = const [],
    this.uploadedById,
    this.uploadedByName = 'Admin',
    this.createdAt,
    this.updatedAt,
  });

  factory ProjectDocumentModel.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> extracted = {};
    Map<String, double> confs = {};

    if (json['extracted_data'] != null) {
      if (json['extracted_data'] is Map) {
        extracted = Map<String, dynamic>.from(json['extracted_data'] as Map);
      } else if (json['extracted_data'] is String) {
        try {
          extracted = Map<String, dynamic>.from(jsonDecode(json['extracted_data']));
        } catch (_) {}
      }
    }

    if (json['confidence_scores'] != null && json['confidence_scores'] is Map) {
      final map = json['confidence_scores'] as Map;
      map.forEach((k, v) {
        if (v is num) confs[k.toString()] = v.toDouble();
      });
    } else if (extracted.containsKey('_confidence') && extracted['_confidence'] is Map) {
      final map = extracted['_confidence'] as Map;
      map.forEach((k, v) {
        if (v is num) confs[k.toString()] = v.toDouble();
      });
      extracted.remove('_confidence');
    }

    final schemaList = (json['fields_schema'] as List?)
            ?.map((f) => ExtractionFieldModel.fromJson(f as Map<String, dynamic>))
            .toList() ??
        [];

    return ProjectDocumentModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      docUniqueId: json['doc_unique_id']?.toString() ?? '',
      documentTypeId: (json['document_type_id'] as num?)?.toInt(),
      documentTypeName: json['document_type_name']?.toString() ?? 'General',
      title: json['title']?.toString() ?? '',
      originalFilename: json['original_filename']?.toString() ?? '',
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      mimeType: json['mime_type']?.toString() ?? 'application/pdf',
      status: json['status']?.toString() ?? 'Completed',
      errorMessage: json['error_message']?.toString(),
      extractedData: extracted,
      confidenceScores: confs,
      aiProvider: json['ai_provider']?.toString() ?? 'Local High-Precision OCR',
      rawOcrText: json['raw_ocr_text']?.toString() ?? '',
      fieldsSchema: schemaList,
      uploadedById: (json['uploaded_by_id'] as num?)?.toInt(),
      uploadedByName: json['uploaded_by_name']?.toString() ?? 'Admin',
      createdAt: _parseUtc(json['created_at']?.toString()),
      updatedAt: _parseUtc(json['updated_at']?.toString()),
    );
  }

  double? confidenceFor(String fieldKey) => confidenceScores[fieldKey];

  String get formattedFileSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  bool get isPdf => mimeType.contains('pdf') || originalFilename.toLowerCase().endsWith('.pdf');
  bool get isImage =>
      mimeType.contains('image') ||
      originalFilename.toLowerCase().endsWith('.jpg') ||
      originalFilename.toLowerCase().endsWith('.jpeg') ||
      originalFilename.toLowerCase().endsWith('.png') ||
      originalFilename.toLowerCase().endsWith('.bmp') ||
      originalFilename.toLowerCase().endsWith('.webp') ||
      originalFilename.toLowerCase().endsWith('.tiff');
}

class AiConfigModel {
  final bool isConfigured;
  final String maskedKey;
  final String status;
  final String provider;
  final String model;
  final String message;

  AiConfigModel({
    required this.isConfigured,
    required this.maskedKey,
    required this.status,
    required this.provider,
    required this.model,
    required this.message,
  });

  factory AiConfigModel.fromJson(Map<String, dynamic> json) {
    return AiConfigModel(
      isConfigured: json['is_configured'] as bool? ?? false,
      maskedKey: json['masked_key']?.toString() ?? '',
      status: json['status']?.toString() ?? 'offline',
      provider: json['provider']?.toString() ?? 'Local OCR Engine',
      model: json['model']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
    );
  }
}
