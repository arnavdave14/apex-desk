import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/providers/document_provider.dart';
import 'package:project_office/services/document_service.dart';

class MockResilientDocumentService extends DocumentService {
  final List<String> uploadedFiles = [];
  int delayMs;

  MockResilientDocumentService({this.delayMs = 20});

  @override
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
    return {
      'items': <ProjectDocumentModel>[],
      'total': uploadedFiles.length,
      'filtered_total': uploadedFiles.length,
    };
  }

  @override
  Future<ProjectDocumentModel?> uploadDocument({
    required Uint8List fileBytes,
    required String filename,
    int? projectId,
    int? documentTypeId,
    String? title,
  }) async {
    if (delayMs > 0) {
      await Future.delayed(Duration(milliseconds: delayMs));
    }
    uploadedFiles.add(filename);
    return ProjectDocumentModel(
      id: uploadedFiles.length,
      docUniqueId: 'uid-${uploadedFiles.length}',
      documentTypeId: documentTypeId ?? 1,
      documentTypeName: 'General',
      title: title ?? filename,
      originalFilename: filename,
      fileSizeBytes: fileBytes.length,
      mimeType: 'application/pdf',
      status: 'Completed',
      extractedData: const {},
      confidenceScores: const {},
      aiProvider: 'Local Test OCR',
      rawOcrText: 'Sample test text',
      fieldsSchema: const [],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('BatchUploadQueue Lifecycle & Navigation Resilience Tests', () {
    test('Batch queue of 5 documents survives tab navigation and filter changes', () async {
      final mockService = MockResilientDocumentService(delayMs: 30);
      final container = ProviderContainer(
        overrides: [
          documentServiceProvider.overrideWithValue(mockService),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(batchUploadQueueProvider.notifier);

      // Create 5 test items in the batch queue
      final items = List<BatchUploadItem>.generate(
        5,
        (i) => BatchUploadItem(
          id: 'item-$i',
          filename: 'doc_${i + 1}.pdf',
          bytes: Uint8List.fromList([i, 1, 2]),
          title: 'Document ${i + 1}',
        ),
      );

      notifier.setQueue(items);
      expect(container.read(batchUploadQueueProvider).items.length, 5);
      expect(container.read(batchUploadQueueProvider).items.every((it) => it.step == UploadStep.idle), isTrue);

      // Start processing the queue in background
      final processingFuture = notifier.processQueue();

      // Verify processing started
      await Future.delayed(const Duration(milliseconds: 10));
      expect(container.read(batchUploadQueueProvider).isProcessing, isTrue);

      // SIMULATE USER ACTION 1: Click "All Records" tab
      // In the real app, user switches tab which changes filter and unmounts/remounts tabs
      container.read(documentFilterProvider.notifier).update(
        (s) => s.copyWith(status: 'All'),
      );
      expect(container.read(documentFilterProvider).status, 'All');

      // Verify queue is STILL PROCESSING in background despite user clicking "All Records"!
      expect(container.read(batchUploadQueueProvider).isProcessing, isTrue);

      // SIMULATE USER ACTION 2: Change status filter, search query, date filter
      container.read(documentFilterProvider.notifier).update(
        (s) => s.copyWith(status: 'Completed', searchQuery: 'contract', dateType: 'document'),
      );
      expect(container.read(documentFilterProvider).status, 'Completed');
      expect(container.read(documentFilterProvider).searchQuery, 'contract');

      // SIMULATE USER ACTION 3: Refresh Document Section (loadDocuments)
      await container.read(documentListProvider.notifier).loadDocuments();

      // Verify queue is STILL intact and processing
      expect(container.read(batchUploadQueueProvider).isProcessing, isTrue);
      expect(container.read(batchUploadQueueProvider).items.length, 5);

      // Await queue completion
      await processingFuture;

      final finalState = container.read(batchUploadQueueProvider);
      expect(finalState.isProcessing, isFalse);
      expect(finalState.items.length, 5);
      // All 5 items completed successfully
      expect(finalState.items.every((it) => it.step == UploadStep.completed), isTrue);
      expect(mockService.uploadedFiles.length, 5);
      expect(mockService.uploadedFiles, ['doc_1.pdf', 'doc_2.pdf', 'doc_3.pdf', 'doc_4.pdf', 'doc_5.pdf']);
    });

    test('Explicit cancel cancels ONLY targeted document, remaining queue continues', () async {
      final mockService = MockResilientDocumentService(delayMs: 30);
      final container = ProviderContainer(
        overrides: [
          documentServiceProvider.overrideWithValue(mockService),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(batchUploadQueueProvider.notifier);

      final items = List<BatchUploadItem>.generate(
        5,
        (i) => BatchUploadItem(
          id: 'cancel-test-$i',
          filename: 'doc_cancel_$i.pdf',
          bytes: Uint8List.fromList([i, 10, 20]),
          title: 'Cancel Test $i',
        ),
      );

      notifier.setQueue(items);

      final processingFuture = notifier.processQueue();

      // Wait briefly, then explicitly cancel item #2 (cancel-test-2)
      await Future.delayed(const Duration(milliseconds: 50));
      notifier.cancelItem('cancel-test-2');

      // Verify item 2 is marked cancelled immediately
      final item2 = container.read(batchUploadQueueProvider).items.firstWhere((it) => it.id == 'cancel-test-2');
      expect(item2.isCancelled, isTrue);
      expect(item2.step, UploadStep.cancelled);

      // Wait for rest of queue to finish
      await processingFuture;

      final finalState = container.read(batchUploadQueueProvider);
      // Exactly item 2 cancelled
      expect(finalState.items.firstWhere((it) => it.id == 'cancel-test-2').step, UploadStep.cancelled);
      // Other 4 completed
      final completed = finalState.items.where((it) => it.step == UploadStep.completed).toList();
      expect(completed.length, 4);
      expect(mockService.uploadedFiles.contains('doc_cancel_2.pdf'), isFalse);
      expect(mockService.uploadedFiles.length, 4);
    });

    test('Batch queue handles 10 documents sequentially', () async {
      final mockService = MockResilientDocumentService(delayMs: 10);
      final container = ProviderContainer(
        overrides: [
          documentServiceProvider.overrideWithValue(mockService),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(batchUploadQueueProvider.notifier);

      final items = List<BatchUploadItem>.generate(
        10,
        (i) => BatchUploadItem(
          id: 'batch10-$i',
          filename: 'doc_10_$i.pdf',
          bytes: Uint8List.fromList([i]),
          title: 'Batch10 Doc $i',
        ),
      );

      notifier.setQueue(items);
      expect(container.read(batchUploadQueueProvider).items.length, 10);

      await notifier.processQueue();

      final finalState = container.read(batchUploadQueueProvider);
      expect(finalState.items.length, 10);
      expect(finalState.items.every((it) => it.step == UploadStep.completed), isTrue);
      expect(mockService.uploadedFiles.length, 10);
      expect(mockService.uploadedFiles, [
        'doc_10_0.pdf',
        'doc_10_1.pdf',
        'doc_10_2.pdf',
        'doc_10_3.pdf',
        'doc_10_4.pdf',
        'doc_10_5.pdf',
        'doc_10_6.pdf',
        'doc_10_7.pdf',
        'doc_10_8.pdf',
        'doc_10_9.pdf',
      ]);
    });
  });
}
