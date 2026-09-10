import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider, StateProvider;
import '../models/document_model.dart';
import '../services/document_service.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'notification_provider.dart';

final documentServiceProvider =
    Provider<DocumentService>((ref) => DocumentService());

// ─── Upload Progress Provider ──────────────────────────────────────────────
class UploadProgressNotifier extends StateNotifier<UploadStep> {
  UploadProgressNotifier() : super(UploadStep.idle);

  void set(UploadStep step) => state = step;
  void reset() => state = UploadStep.idle;
}

final uploadProgressProvider =
    StateNotifierProvider<UploadProgressNotifier, UploadStep>(
  (ref) => UploadProgressNotifier(),
);

// ─── Document Types Provider ───────────────────────────────────────────────
final documentTypesProvider = StateNotifierProvider<DocumentTypesNotifier,
    AsyncValue<List<DocumentTypeModel>>>(
  (ref) => DocumentTypesNotifier(ref),
);

class DocumentTypesNotifier
    extends StateNotifier<AsyncValue<List<DocumentTypeModel>>> {
  final Ref _ref;

  DocumentTypesNotifier(this._ref) : super(const AsyncValue.loading()) {
    loadTypes();
  }

  Future<void> loadTypes() async {
    state = const AsyncValue.loading();
    try {
      final types = await _ref.read(documentServiceProvider).getDocumentTypes();
      state = AsyncValue.data(types);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<DocumentTypeModel?> addType({
    required String name,
    String? code,
    String? description,
    String icon = 'fileText',
  }) async {
    final rawCode = (code != null && code.isNotEmpty) ? code : name.trim();
    String generatedCode = rawCode.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
    if (generatedCode.isEmpty) {
      generatedCode = 'DOC_${DateTime.now().millisecondsSinceEpoch % 100000}';
    }

    final created = await _ref.read(documentServiceProvider).createDocumentType(
          name: name,
          code: generatedCode,
          description: description,
          icon: icon,
        );
    if (created != null) await loadTypes();
    return created;
  }

  Future<bool> deleteType(int typeId) async {
    final ok =
        await _ref.read(documentServiceProvider).deleteDocumentType(typeId);
    if (ok) await loadTypes();
    return ok;
  }
}

// ─── Extraction Fields per Type ────────────────────────────────────────────
final extractionFieldsFamily = StateNotifierProvider.family<
    ExtractionFieldsNotifier, AsyncValue<List<ExtractionFieldModel>>, int>(
  (ref, typeId) => ExtractionFieldsNotifier(ref, typeId),
);

class ExtractionFieldsNotifier
    extends StateNotifier<AsyncValue<List<ExtractionFieldModel>>> {
  final Ref _ref;
  final int typeId;

  ExtractionFieldsNotifier(this._ref, this.typeId)
      : super(const AsyncValue.loading()) {
    loadFields();
  }

  Future<void> loadFields() async {
    state = const AsyncValue.loading();
    try {
      final fields =
          await _ref.read(documentServiceProvider).getExtractionFields(typeId);
      state = AsyncValue.data(fields);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<ExtractionFieldModel?> addField({
    required String fieldKey,
    required String fieldLabel,
    String fieldType = 'text',
    String? descriptionHint,
    bool isRequired = false,
    bool isSearchable = true,
  }) async {
    final created =
        await _ref.read(documentServiceProvider).createExtractionField(
              typeId: typeId,
              fieldKey: fieldKey,
              fieldLabel: fieldLabel,
              fieldType: fieldType,
              descriptionHint: descriptionHint,
              isRequired: isRequired,
              isSearchable: isSearchable,
            );
    if (created != null) await loadFields();
    return created;
  }

  Future<bool> updateField({
    required int fieldId,
    String? fieldLabel,
    String? fieldType,
    String? descriptionHint,
    bool? isRequired,
    bool? isSearchable,
    int? displayOrder,
  }) async {
    final ok = await _ref.read(documentServiceProvider).updateExtractionField(
          fieldId: fieldId,
          fieldLabel: fieldLabel,
          fieldType: fieldType,
          descriptionHint: descriptionHint,
          isRequired: isRequired,
          isSearchable: isSearchable,
          displayOrder: displayOrder,
        );
    if (ok) await loadFields();
    return ok;
  }

  Future<bool> deleteField(int fieldId) async {
    final ok =
        await _ref.read(documentServiceProvider).deleteExtractionField(fieldId);
    if (ok) await loadFields();
    return ok;
  }
}

// ─── Documents Filter State ────────────────────────────────────────────────
class DocumentFilterState {
  final int? documentTypeId;
  final String status;
  final String searchQuery;
  final String? dateFrom;
  final String? dateTo;
  final String? uploadedBy;

  const DocumentFilterState({
    this.documentTypeId,
    this.status = 'All',
    this.searchQuery = '',
    this.dateFrom,
    this.dateTo,
    this.uploadedBy,
  });

  DocumentFilterState copyWith({
    int? Function()? documentTypeId,
    String? status,
    String? searchQuery,
    String? Function()? dateFrom,
    String? Function()? dateTo,
    String? Function()? uploadedBy,
  }) {
    return DocumentFilterState(
      documentTypeId:
          documentTypeId != null ? documentTypeId() : this.documentTypeId,
      status: status ?? this.status,
      searchQuery: searchQuery ?? this.searchQuery,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
      uploadedBy: uploadedBy != null ? uploadedBy() : this.uploadedBy,
    );
  }
}

final documentFilterProvider =
    StateProvider<DocumentFilterState>((ref) => const DocumentFilterState());

// ─── Document List State ───────────────────────────────────────────────────
class DocumentListState {
  final bool isLoading;
  final List<ProjectDocumentModel> documents;
  final int totalCount;
  final int completedCount;
  final int needsReviewCount;
  final int processingCount;
  final int failedCount;
  final String? errorMessage;

  const DocumentListState({
    this.isLoading = false,
    this.documents = const [],
    this.totalCount = 0,
    this.completedCount = 0,
    this.needsReviewCount = 0,
    this.processingCount = 0,
    this.failedCount = 0,
    this.errorMessage,
  });

  DocumentListState copyWith({
    bool? isLoading,
    List<ProjectDocumentModel>? documents,
    int? totalCount,
    int? completedCount,
    int? needsReviewCount,
    int? processingCount,
    int? failedCount,
    String? errorMessage,
  }) {
    return DocumentListState(
      isLoading: isLoading ?? this.isLoading,
      documents: documents ?? this.documents,
      totalCount: totalCount ?? this.totalCount,
      completedCount: completedCount ?? this.completedCount,
      needsReviewCount: needsReviewCount ?? this.needsReviewCount,
      processingCount: processingCount ?? this.processingCount,
      failedCount: failedCount ?? this.failedCount,
      errorMessage: errorMessage,
    );
  }
}

final documentListProvider =
    StateNotifierProvider<DocumentListNotifier, DocumentListState>(
  (ref) => DocumentListNotifier(ref),
);

class DocumentListNotifier extends StateNotifier<DocumentListState> {
  final Ref _ref;

  DocumentListNotifier(this._ref)
      : super(const DocumentListState(isLoading: true)) {
    loadDocuments();
  }

  Future<void> loadDocuments() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final filters = _ref.read(documentFilterProvider);
      final res = await _ref.read(documentServiceProvider).getDocuments(
            documentTypeId: filters.documentTypeId,
            status: filters.status,
            search: filters.searchQuery,
            dateFrom: filters.dateFrom,
            dateTo: filters.dateTo,
            limit: 100,
          );

      final items = (res['items'] as List<ProjectDocumentModel>?) ?? [];
      final total = (res['total'] as int?) ?? items.length;
      final completed =
          items.where((d) => d.status.toLowerCase() == 'completed').length;
      final needsReview =
          items.where((d) => d.status.toLowerCase() == 'needs review').length;
      final processing =
          items.where((d) => d.status.toLowerCase() == 'processing').length;
      final failed =
          items.where((d) => d.status.toLowerCase() == 'failed').length;

      state = state.copyWith(
        isLoading: false,
        documents: items,
        totalCount: total,
        completedCount: completed,
        needsReviewCount: needsReview,
        processingCount: processing,
        failedCount: failed,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<ProjectDocumentModel?> uploadAndProcess({
    required Uint8List fileBytes,
    required String filename,
    int? documentTypeId,
    String? title,
  }) async {
    final doc = await _ref.read(documentServiceProvider).uploadDocument(
          fileBytes: fileBytes,
          filename: filename,
          documentTypeId: documentTypeId,
          title: title,
        );
    if (doc != null) {
      final currentDocs = state.documents.where((d) => d.id != doc.id).toList();
      state = state.copyWith(
        documents: [doc, ...currentDocs],
        totalCount: state.totalCount + 1,
        completedCount: doc.status.toLowerCase() == 'completed'
            ? state.completedCount + 1
            : state.completedCount,
        needsReviewCount: doc.status.toLowerCase() == 'needs review'
            ? state.needsReviewCount + 1
            : state.needsReviewCount,
      );
      await loadDocuments();
      try {
        _ref.read(notificationProvider.notifier).addNotification(
          AppNotification(
            title: 'New Document Uploaded',
            message: '${doc.title.isNotEmpty ? doc.title : doc.originalFilename} (${doc.documentTypeName.isNotEmpty ? doc.documentTypeName : 'Document'}) was processed with AI.',
            time: 'Just now',
            icon: LucideIcons.fileText,
            category: 'Documents',
            isRead: false,
            destination: '/admin/documents',
            priority: 'Normal',
            entityType: 'document',
            entityId: '${doc.id}',
          ),
        );
      } catch (_) {}
    }
    return doc;
  }

  Future<bool> deleteDoc(int docId) async {
    final ok = await _ref.read(documentServiceProvider).deleteDocument(docId);
    if (ok) {
      state = state.copyWith(
        documents: state.documents.where((d) => d.id != docId).toList(),
        totalCount: state.totalCount > 0 ? state.totalCount - 1 : 0,
      );
    }
    return ok;
  }

  Future<ProjectDocumentModel?> replaceDoc({
    required int docId,
    required Uint8List fileBytes,
    required String filename,
  }) async {
    final updated = await _ref.read(documentServiceProvider).replaceDocument(
          docId: docId,
          fileBytes: fileBytes,
          filename: filename,
        );
    if (updated != null) {
      state = state.copyWith(
        documents: state.documents.map((d) => d.id == docId ? updated : d).toList(),
      );
      await loadDocuments();
    }
    return updated;
  }

  Future<ProjectDocumentModel?> retryExtraction(int docId) async {
    return reprocessDoc(docId);
  }

  Future<ProjectDocumentModel?> reprocessDoc(int docId) async {
    final updated =
        await _ref.read(documentServiceProvider).reprocessDocument(docId);
    if (updated != null) {
      state = state.copyWith(
        documents: state.documents.map((d) => d.id == docId ? updated : d).toList(),
      );
      await loadDocuments();
    }
    return updated;
  }

  Future<ProjectDocumentModel?> updateExtractedData({
    required int docId,
    String? title,
    int? documentTypeId,
    required Map<String, dynamic> extractedData,
    String? status,
  }) async {
    final updated = await _ref.read(documentServiceProvider).updateDocumentData(
          docId: docId,
          title: title,
          documentTypeId: documentTypeId,
          extractedData: extractedData,
          status: status,
        );
    if (updated != null) {
      state = state.copyWith(
        documents: state.documents.map((d) => d.id == docId ? updated : d).toList(),
      );
      await loadDocuments();
    }
    return updated;
  }
}
