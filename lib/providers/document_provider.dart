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

// ─── Decoupled Batch Upload Queue Provider ─────────────────────────────────

class BatchUploadItem {
  final String id;
  final String filename;
  final Uint8List bytes;
  String title;
  int? typeId;
  UploadStep step;
  String? error;
  ProjectDocumentModel? result;
  bool isCancelled;

  BatchUploadItem({
    required this.id,
    required this.filename,
    required this.bytes,
    required this.title,
    this.typeId,
    this.step = UploadStep.idle,
    this.error,
    this.result,
    this.isCancelled = false,
  });

  BatchUploadItem copyWith({
    String? id,
    String? filename,
    Uint8List? bytes,
    String? title,
    int? typeId,
    UploadStep? step,
    String? error,
    ProjectDocumentModel? result,
    bool? isCancelled,
  }) {
    return BatchUploadItem(
      id: id ?? this.id,
      filename: filename ?? this.filename,
      bytes: bytes ?? this.bytes,
      title: title ?? this.title,
      typeId: typeId ?? this.typeId,
      step: step ?? this.step,
      error: error ?? this.error,
      result: result ?? this.result,
      isCancelled: isCancelled ?? this.isCancelled,
    );
  }
}

class BatchUploadQueueState {
  final List<BatchUploadItem> items;
  final bool isProcessing;
  final int activeIndex;

  const BatchUploadQueueState({
    this.items = const [],
    this.isProcessing = false,
    this.activeIndex = -1,
  });

  BatchUploadQueueState copyWith({
    List<BatchUploadItem>? items,
    bool? isProcessing,
    int? activeIndex,
  }) {
    return BatchUploadQueueState(
      items: items ?? this.items,
      isProcessing: isProcessing ?? this.isProcessing,
      activeIndex: activeIndex ?? this.activeIndex,
    );
  }

  int get totalCount => items.length;
  int get completedCount => items.where((it) => it.step == UploadStep.completed).length;
  int get activeCount => items.where((it) => it.step.isActive).length;
  int get failedCount => items.where((it) => it.step == UploadStep.failed && !it.isCancelled).length;
  int get cancelledCount => items.where((it) => it.isCancelled || it.step == UploadStep.cancelled).length;
  int get pendingCount => items.where((it) => it.step == UploadStep.idle && !it.isCancelled).length;
  bool get hasActiveOrPending => isProcessing || items.any((it) => it.step.isActive || (it.step == UploadStep.idle && !it.isCancelled));
}

class BatchUploadQueueNotifier extends StateNotifier<BatchUploadQueueState> {
  final Ref _ref;

  BatchUploadQueueNotifier(this._ref) : super(const BatchUploadQueueState());

  void setQueue(List<BatchUploadItem> queue) {
    state = state.copyWith(items: queue);
  }

  void addFiles(List<({String name, Uint8List bytes})> files, {int? defaultTypeId}) {
    final List<BatchUploadItem> newItems = [];
    for (final f in files) {
      if (f.bytes.length > 25 * 1024 * 1024) continue;
      final cleanTitle = f.name
          .replaceAll(RegExp(r'\.[^.]+$'), '')
          .replaceAll(RegExp(r'[_-]'), ' ');
      newItems.add(BatchUploadItem(
        id: '${DateTime.now().millisecondsSinceEpoch}_${state.items.length + newItems.length}',
        filename: f.name,
        bytes: f.bytes,
        title: cleanTitle,
        typeId: defaultTypeId,
      ));
    }
    state = state.copyWith(items: [...state.items, ...newItems]);
  }

  void updateItemTitle(String id, String newTitle) {
    state = state.copyWith(
      items: state.items.map((it) => it.id == id ? it.copyWith(title: newTitle) : it).toList(),
    );
  }

  void updateItemTypeId(String id, int? typeId) {
    state = state.copyWith(
      items: state.items.map((it) => it.id == id ? it.copyWith(typeId: typeId) : it).toList(),
    );
  }

  void cancelItem(String id) {
    state = state.copyWith(
      items: state.items.map((it) {
        if (it.id == id) {
          return it.copyWith(
            isCancelled: true,
            step: UploadStep.cancelled,
            error: 'Cancelled by user',
          );
        }
        return it;
      }).toList(),
    );
  }

  void clearQueue() {
    if (state.isProcessing) return;
    state = const BatchUploadQueueState();
  }

  void clearFinished() {
    state = state.copyWith(
      items: state.items.where((it) => it.step.isActive || (it.step == UploadStep.idle && !it.isCancelled)).toList(),
    );
  }

  Future<void> retryItem(String id) async {
    final idx = state.items.indexWhere((it) => it.id == id);
    if (idx == -1) return;
    final item = state.items[idx];
    state = state.copyWith(
      items: [
        for (int i = 0; i < state.items.length; i++)
          if (i == idx)
            item.copyWith(step: UploadStep.idle, error: null, isCancelled: false)
          else
            state.items[i]
      ],
    );
    if (!state.isProcessing) {
      await processQueue();
    }
  }

  Future<void> processQueue() async {
    if (state.isProcessing) return;
    state = state.copyWith(isProcessing: true);

    try {
      for (int i = 0; i < state.items.length; i++) {
        final current = state.items[i];
        if (current.isCancelled || current.step == UploadStep.completed) continue;

        state = state.copyWith(
          activeIndex: i,
          items: [
            for (int k = 0; k < state.items.length; k++)
              if (k == i) state.items[k].copyWith(step: UploadStep.uploading, error: null) else state.items[k]
          ],
        );

        if (state.items[i].isCancelled) continue;

        try {
          await Future.delayed(const Duration(milliseconds: 150));
          if (state.items[i].isCancelled) continue;

          state = state.copyWith(
            items: [
              for (int k = 0; k < state.items.length; k++)
                if (k == i) state.items[k].copyWith(step: UploadStep.ocr) else state.items[k]
            ],
          );
          await Future.delayed(const Duration(milliseconds: 150));
          if (state.items[i].isCancelled) continue;

          state = state.copyWith(
            items: [
              for (int k = 0; k < state.items.length; k++)
                if (k == i) state.items[k].copyWith(step: UploadStep.extracting) else state.items[k]
            ],
          );

          final doc = await _ref.read(documentListProvider.notifier).uploadAndProcess(
            fileBytes: current.bytes,
            filename: current.filename,
            documentTypeId: current.typeId,
            title: current.title,
          );

          if (state.items[i].isCancelled) continue;

          if (doc != null) {
            state = state.copyWith(
              items: [
                for (int k = 0; k < state.items.length; k++)
                  if (k == i) state.items[k].copyWith(step: UploadStep.completed, result: doc, error: null) else state.items[k]
              ],
            );
          } else {
            state = state.copyWith(
              items: [
                for (int k = 0; k < state.items.length; k++)
                  if (k == i) state.items[k].copyWith(step: UploadStep.failed, error: 'Upload returned no result') else state.items[k]
              ],
            );
          }
        } catch (e) {
          if (!state.items[i].isCancelled) {
            state = state.copyWith(
              items: [
                for (int k = 0; k < state.items.length; k++)
                  if (k == i) state.items[k].copyWith(step: UploadStep.failed, error: e.toString()) else state.items[k]
              ],
            );
          }
        }

        try {
          await _ref.read(documentListProvider.notifier).loadDocuments();
        } catch (_) {}
      }
    } finally {
      state = state.copyWith(isProcessing: false, activeIndex: -1);
    }
  }
}

final batchUploadQueueProvider =
    StateNotifierProvider<BatchUploadQueueNotifier, BatchUploadQueueState>(
  (ref) => BatchUploadQueueNotifier(ref),
);

// ─── Document Multiple Selection Provider ──────────────────────────────────

class DocumentSelectionState {
  final bool isSelectionMode;
  final Set<int> selectedIds;

  const DocumentSelectionState({
    this.isSelectionMode = false,
    this.selectedIds = const <int>{},
  });

  DocumentSelectionState copyWith({
    bool? isSelectionMode,
    Set<int>? selectedIds,
  }) {
    return DocumentSelectionState(
      isSelectionMode: isSelectionMode ?? this.isSelectionMode,
      selectedIds: selectedIds ?? this.selectedIds,
    );
  }

  bool isSelected(int id) => selectedIds.contains(id);
  int get count => selectedIds.length;
}

class DocumentSelectionNotifier extends StateNotifier<DocumentSelectionState> {
  DocumentSelectionNotifier() : super(const DocumentSelectionState());

  void enterSelectionMode([int? initialDocId]) {
    state = DocumentSelectionState(
      isSelectionMode: true,
      selectedIds: initialDocId != null ? <int>{initialDocId} : <int>{},
    );
  }

  void exitSelectionMode() {
    state = const DocumentSelectionState(isSelectionMode: false, selectedIds: <int>{});
  }

  void toggle(int id) {
    final next = Set<int>.from(state.selectedIds);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = state.copyWith(selectedIds: next);
  }

  void selectAll(List<int> ids) {
    state = state.copyWith(selectedIds: ids.toSet());
  }

  void clearSelection() {
    state = state.copyWith(selectedIds: const <int>{});
  }
}

final documentSelectionProvider =
    StateNotifierProvider<DocumentSelectionNotifier, DocumentSelectionState>(
  (ref) => DocumentSelectionNotifier(),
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
  final int? projectId;
  final int? documentTypeId;
  final String status;
  final String searchQuery;
  final String? dateFrom;
  final String? dateTo;
  final String? uploadedBy;
  final int? uploadedById;
  final String dateType; // "expiry", "document", "upload"
  final int? month;
  final int? year;
  final int? expiringDays;

  const DocumentFilterState({
    this.projectId,
    this.documentTypeId,
    this.status = 'All',
    this.searchQuery = '',
    this.dateFrom,
    this.dateTo,
    this.uploadedBy,
    this.uploadedById,
    this.dateType = 'expiry',
    this.month,
    this.year,
    this.expiringDays,
  });

  DocumentFilterState copyWith({
    int? Function()? projectId,
    int? Function()? documentTypeId,
    String? status,
    String? searchQuery,
    String? Function()? dateFrom,
    String? Function()? dateTo,
    String? Function()? uploadedBy,
    int? Function()? uploadedById,
    String? dateType,
    int? Function()? month,
    int? Function()? year,
    int? Function()? expiringDays,
  }) {
    return DocumentFilterState(
      projectId: projectId != null ? projectId() : this.projectId,
      documentTypeId:
          documentTypeId != null ? documentTypeId() : this.documentTypeId,
      status: status ?? this.status,
      searchQuery: searchQuery ?? this.searchQuery,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
      uploadedBy: uploadedBy != null ? uploadedBy() : this.uploadedBy,
      uploadedById: uploadedById != null ? uploadedById() : this.uploadedById,
      dateType: dateType ?? this.dateType,
      month: month != null ? month() : this.month,
      year: year != null ? year() : this.year,
      expiringDays: expiringDays != null ? expiringDays() : this.expiringDays,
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
  final int filteredTotal;
  final int completedCount;
  final int needsReviewCount;
  final int processingCount;
  final int failedCount;
  final String? errorMessage;

  const DocumentListState({
    this.isLoading = false,
    this.documents = const [],
    this.totalCount = 0,
    this.filteredTotal = 0,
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
    int? filteredTotal,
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
      filteredTotal: filteredTotal ?? this.filteredTotal,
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

  Future<void> loadDocuments({int limit = 100, int offset = 0}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final filters = _ref.read(documentFilterProvider);
      final res = await _ref.read(documentServiceProvider).getDocuments(
            projectId: filters.projectId,
            documentTypeId: filters.documentTypeId,
            status: filters.status,
            search: filters.searchQuery,
            dateType: filters.dateType,
            month: filters.month,
            year: filters.year,
            dateFrom: filters.dateFrom,
            dateTo: filters.dateTo,
            expiringDays: filters.expiringDays,
            uploadedById: filters.uploadedById,
            uploadedBy: filters.uploadedBy,
            limit: limit,
            offset: offset,
          );

      final items = (res['items'] as List<ProjectDocumentModel>?) ?? [];
      final total = (res['total'] as int?) ?? items.length;
      final filteredTot = (res['filtered_total'] as int?) ?? items.length;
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
        filteredTotal: filteredTot,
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
    int? projectId,
    int? documentTypeId,
    String? title,
  }) async {
    final doc = await _ref.read(documentServiceProvider).uploadDocument(
          fileBytes: fileBytes,
          filename: filename,
          projectId: projectId,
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

  Future<Map<String, dynamic>> bulkDeleteDocs(List<int> docIds) async {
    // ── Level 1 Frontend Active Upload Protection ──
    final queueState = _ref.read(batchUploadQueueProvider);
    final activeQueueDocIds = <int>{};
    for (final item in queueState.items) {
      if (item.step.isActive && item.result != null) {
        activeQueueDocIds.add(item.result!.id);
      }
    }

    final activeLoadedDocIds = state.documents
        .where((d) => d.status.toLowerCase() == 'processing' || d.status.toLowerCase() == 'uploading')
        .map((d) => d.id)
        .toSet();

    final allActiveIds = {...activeQueueDocIds, ...activeLoadedDocIds};
    final skippedFrontendActiveIds = docIds.where((id) => allActiveIds.contains(id)).toList();
    final eligibleIds = docIds.where((id) => !allActiveIds.contains(id)).toList();

    if (eligibleIds.isEmpty) {
      return {
        'deleted_count': 0,
        'deleted_ids': <int>[],
        'skipped_active_ids': skippedFrontendActiveIds,
      };
    }

    final res = await _ref.read(documentServiceProvider).bulkDeleteDocuments(eligibleIds);
    final deletedCount = (res['deleted_count'] as int?) ?? 0;
    final backendSkipped = (res['skipped_active_ids'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? <int>[];
    final combinedSkipped = {...skippedFrontendActiveIds, ...backendSkipped}.toList();

    if (deletedCount > 0) {
      final deletedSet = ((res['deleted_ids'] as List<dynamic>?)?.map((e) => (e as num).toInt()) ?? eligibleIds).toSet();
      state = state.copyWith(
        documents: state.documents.where((d) => !deletedSet.contains(d.id)).toList(),
        totalCount: state.totalCount >= deletedCount ? state.totalCount - deletedCount : 0,
      );
      await loadDocuments();
    }

    return {
      'deleted_count': deletedCount,
      'deleted_ids': (res['deleted_ids'] as List<dynamic>?)?.map((e) => (e as num).toInt()).toList() ?? <int>[],
      'skipped_active_ids': combinedSkipped,
    };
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

// ─── Scoped Project Documents State & Provider ──────────────────────────────

class ProjectDocumentFilterState {
  final int? documentTypeId;
  final String status;
  final String searchQuery;
  final String? dateFrom;
  final String? dateTo;
  final String? uploadedBy;
  final int? uploadedById;
  final bool onlyMyUploads;
  final String dateType;
  final int? month;
  final int? year;

  const ProjectDocumentFilterState({
    this.documentTypeId,
    this.status = 'All',
    this.searchQuery = '',
    this.dateFrom,
    this.dateTo,
    this.uploadedBy,
    this.uploadedById,
    this.onlyMyUploads = false,
    this.dateType = 'created',
    this.month,
    this.year,
  });

  ProjectDocumentFilterState copyWith({
    int? Function()? documentTypeId,
    String? status,
    String? searchQuery,
    String? Function()? dateFrom,
    String? Function()? dateTo,
    String? Function()? uploadedBy,
    int? Function()? uploadedById,
    bool? onlyMyUploads,
    String? dateType,
    int? Function()? month,
    int? Function()? year,
  }) {
    return ProjectDocumentFilterState(
      documentTypeId: documentTypeId != null ? documentTypeId() : this.documentTypeId,
      status: status ?? this.status,
      searchQuery: searchQuery ?? this.searchQuery,
      dateFrom: dateFrom != null ? dateFrom() : this.dateFrom,
      dateTo: dateTo != null ? dateTo() : this.dateTo,
      uploadedBy: uploadedBy != null ? uploadedBy() : this.uploadedBy,
      uploadedById: uploadedById != null ? uploadedById() : this.uploadedById,
      onlyMyUploads: onlyMyUploads ?? this.onlyMyUploads,
      dateType: dateType ?? this.dateType,
      month: month != null ? month() : this.month,
      year: year != null ? year() : this.year,
    );
  }
}

class ProjectDocumentListNotifier extends StateNotifier<DocumentListState> {
  final Ref _ref;
  final String projectId;
  ProjectDocumentFilterState _filter = const ProjectDocumentFilterState();

  ProjectDocumentFilterState get filter => _filter;

  ProjectDocumentListNotifier(this._ref, this.projectId)
      : super(const DocumentListState(isLoading: true)) {
    loadDocuments();
  }

  void updateFilter(ProjectDocumentFilterState newFilter) {
    _filter = newFilter;
    loadDocuments();
  }

  void resetFilter() {
    _filter = const ProjectDocumentFilterState();
    loadDocuments();
  }

  Future<void> refresh() => loadDocuments();

  Future<void> loadDocuments({int limit = 100, int offset = 0}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final parsedProjId = int.tryParse(projectId);
      final res = await _ref.read(documentServiceProvider).getDocuments(
            projectId: parsedProjId,
            documentTypeId: _filter.documentTypeId,
            status: _filter.status,
            search: _filter.searchQuery,
            dateType: _filter.dateType,
            month: _filter.month,
            year: _filter.year,
            dateFrom: _filter.dateFrom,
            dateTo: _filter.dateTo,
            uploadedById: _filter.uploadedById,
            uploadedBy: _filter.uploadedBy,
            limit: limit,
            offset: offset,
          );

      final items = (res['items'] as List<ProjectDocumentModel>?) ?? [];
      final total = (res['total'] as int?) ?? items.length;
      final filteredTot = (res['filtered_total'] as int?) ?? items.length;
      final completed = items.where((d) => d.status.toLowerCase() == 'completed').length;
      final needsReview = items.where((d) => d.status.toLowerCase() == 'needs review').length;
      final processing = items.where((d) => d.status.toLowerCase() == 'processing').length;
      final failed = items.where((d) => d.status.toLowerCase() == 'failed').length;

      state = state.copyWith(
        isLoading: false,
        documents: items,
        totalCount: total,
        filteredTotal: filteredTot,
        completedCount: completed,
        needsReviewCount: needsReview,
        processingCount: processing,
        failedCount: failed,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<ProjectDocumentModel?> uploadDocument({
    required Uint8List fileBytes,
    required String filename,
    int? documentTypeId,
    String? title,
  }) async {
    final parsedProjId = int.tryParse(projectId);
    final doc = await _ref.read(documentServiceProvider).uploadDocument(
          fileBytes: fileBytes,
          filename: filename,
          projectId: parsedProjId,
          documentTypeId: documentTypeId,
          title: title,
        );
    if (doc != null) {
      await loadDocuments();
    }
    return doc;
  }

  Future<ProjectDocumentModel?> replaceDocument({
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
      await loadDocuments();
    }
    return updated;
  }

  Future<ProjectDocumentModel?> updateMetadata({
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
      await loadDocuments();
    }
    return updated;
  }

  Future<bool> deleteDocument(int docId) async {
    final ok = await _ref.read(documentServiceProvider).deleteDocument(docId);
    if (ok) {
      await loadDocuments();
    }
    return ok;
  }
}

final projectDocumentListFamily = StateNotifierProvider.family<
    ProjectDocumentListNotifier, DocumentListState, String>(
  (ref, projectId) => ProjectDocumentListNotifier(ref, projectId),
);
