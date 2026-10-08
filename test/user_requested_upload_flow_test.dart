import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/providers/document_provider.dart';
import 'package:project_office/services/document_service.dart';

class MockUploadFlowService extends DocumentService {
  final List<String> successfullyUploaded = [];
  final List<String> cancelledDocuments = [];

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
      'total': successfullyUploaded.length,
      'filtered_total': successfullyUploaded.length,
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
    // Artificial delay to simulate real network + OCR processing time
    await Future.delayed(const Duration(milliseconds: 100));
    successfullyUploaded.add(filename);
    return ProjectDocumentModel(
      id: successfullyUploaded.length,
      docUniqueId: 'uid-${successfullyUploaded.length}',
      documentTypeId: documentTypeId ?? 1,
      documentTypeName: 'Invoice',
      title: title ?? filename,
      originalFilename: filename,
      fileSizeBytes: fileBytes.length,
      mimeType: 'application/pdf',
      status: 'Completed',
      extractedData: const {'total': '1500', 'vendor': 'Acme Corp'},
      confidenceScores: const {'total': 0.98},
      aiProvider: 'Local High-Precision OCR',
      rawOcrText: 'INVOICE 1500 Acme Corp',
      fieldsSchema: const [],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('EXACT FLOW TEST: 5 Docs -> Processing/Queued -> Click All Records -> Uploads Continue -> Filter/Search -> Refresh -> Cancel 1 Doc -> Remaining Continue', () async {
    print('\n======================================================');
    print('STARTING EXACT USER FLOW VERIFICATION');
    print('======================================================\n');

    final mockService = MockUploadFlowService();
    final container = ProviderContainer(
      overrides: [
        documentServiceProvider.overrideWithValue(mockService),
      ],
    );
    addTearDown(container.dispose);

    final queueNotifier = container.read(batchUploadQueueProvider.notifier);
    final filterNotifier = container.read(documentFilterProvider.notifier);
    final listNotifier = container.read(documentListProvider.notifier);

    // ─────────────────────────────────────────────────────────────
    // STEP 1: Upload 5 documents (Queue 5 items)
    // ─────────────────────────────────────────────────────────────
    print('[STEP 1] Adding 5 documents to batch queue...');
    final docs = [
      'Document_1_Invoice.pdf',
      'Document_2_Contract.pdf',
      'Document_3_Receipt.pdf',
      'Document_4_Policy.pdf',
      'Document_5_Agreement.pdf',
    ];

    final items = docs.map((name) {
      return BatchUploadItem(
        id: 'id_$name',
        filename: name,
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        title: name.replaceAll('.pdf', ''),
      );
    }).toList();

    queueNotifier.setQueue(items);

    var qState = container.read(batchUploadQueueProvider);
    expect(qState.items.length, 5);
    expect(qState.items.every((i) => i.step == UploadStep.idle), isTrue);
    print(' -> 5 Documents Queued:');
    for (final it in qState.items) {
      print('    • ${it.filename}: ${it.step.label}');
    }

    // ─────────────────────────────────────────────────────────────
    // STEP 2: Start processing (Doc 1 starts, Docs 2-5 are Processing/Queued)
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 2] Processing begins in background (Doc 1 processing, Docs 2-5 queued)...');
    final processingFuture = queueNotifier.processQueue();

    // Allow Doc 1 to begin uploading
    await Future.delayed(const Duration(milliseconds: 50));
    qState = container.read(batchUploadQueueProvider);
    expect(qState.isProcessing, isTrue);
    print(' -> Current Queue State:');
    print('    • Active Document: ${qState.items[qState.activeIndex].filename} (${qState.items[qState.activeIndex].step.label})');
    for (int i = 0; i < qState.items.length; i++) {
      if (i != qState.activeIndex) {
        print('    • ${qState.items[i].filename}: ${qState.items[i].step.label}');
      }
    }

    // ─────────────────────────────────────────────────────────────
    // STEP 3: Click "All Records" tab
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 3] User clicks "All Records" tab...');
    // Switching to All Records changes filter status to "All"
    filterNotifier.update((s) => s.copyWith(status: 'All'));

    // ─────────────────────────────────────────────────────────────
    // STEP 4: Verify uploads CONTINUE
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 4] Verifying uploads CONTINUE in background...');
    await Future.delayed(const Duration(milliseconds: 150));
    qState = container.read(batchUploadQueueProvider);
    expect(qState.isProcessing, isTrue, reason: 'Queue MUST NOT stop when clicking All Records');
    print(' -> Queue is actively running:');
    print('    • Completed so far: ${qState.completedCount}/${qState.totalCount}');
    print('    • Active Document: ${qState.items[qState.activeIndex].filename} (${qState.items[qState.activeIndex].step.label})');

    // ─────────────────────────────────────────────────────────────
    // STEP 5: Change Filter / Search
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 5] User changes Search to "Contract" and Status to "Completed"...');
    filterNotifier.update((s) => s.copyWith(
      searchQuery: 'Contract',
      status: 'Completed',
      dateType: 'document',
    ));
    final currentFilter = container.read(documentFilterProvider);
    expect(currentFilter.searchQuery, 'Contract');
    expect(currentFilter.status, 'Completed');

    // ─────────────────────────────────────────────────────────────
    // STEP 6: Verify uploads CONTINUE
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 6] Verifying uploads CONTINUE despite Filter & Search changes...');
    await Future.delayed(const Duration(milliseconds: 100));
    qState = container.read(batchUploadQueueProvider);
    expect(qState.isProcessing, isTrue, reason: 'Queue MUST NOT stop on search/filter changes');
    print(' -> Queue is still running:');
    print('    • Completed so far: ${qState.completedCount}/${qState.totalCount}');
    print('    • Current step of active doc: ${qState.items[qState.activeIndex].filename} (${qState.items[qState.activeIndex].step.label})');

    // ─────────────────────────────────────────────────────────────
    // STEP 7: Refresh Document List
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 7] User clicks "Refresh" (list reload)...');
    await listNotifier.loadDocuments();

    // ─────────────────────────────────────────────────────────────
    // STEP 8: Verify active/processing documents DO NOT disappear
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 8] Verifying active/processing documents did NOT disappear after refresh...');
    qState = container.read(batchUploadQueueProvider);
    expect(qState.items.length, 5, reason: 'Queue items MUST NOT be wiped on list refresh');
    expect(qState.isProcessing, isTrue, reason: 'Processing MUST NOT terminate on list refresh');
    print(' -> Total items in queue: ${qState.items.length} (none disappeared)');

    // ─────────────────────────────────────────────────────────────
    // STEP 9: Manually Cancel ONE document (Document_3_Receipt.pdf)
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 9] User explicitly clicks CANCEL on "Document_3_Receipt.pdf"...');
    queueNotifier.cancelItem('id_Document_3_Receipt.pdf');

    final doc3 = container.read(batchUploadQueueProvider).items.firstWhere(
      (i) => i.id == 'id_Document_3_Receipt.pdf',
    );
    expect(doc3.isCancelled, isTrue);
    expect(doc3.step, UploadStep.cancelled);
    print(' -> Document 3 is marked: ${doc3.step.label} (Cancelled by user)');

    // ─────────────────────────────────────────────────────────────
    // STEP 10: Verify ONLY Document 3 was cancelled, remainder CONTINUE
    // ─────────────────────────────────────────────────────────────
    print('\n[STEP 10] Awaiting completion of remaining queue items...');
    await processingFuture;

    final finalState = container.read(batchUploadQueueProvider);
    print('\n======================================================');
    print('FINAL BATCH QUEUE STATUS:');
    print('======================================================');
    for (final it in finalState.items) {
      print(' • ${it.filename}: ${it.step.label}');
    }

    // Exact Assertions:
    expect(finalState.isProcessing, isFalse);
    expect(finalState.items.length, 5);

    // Doc 1: Completed
    expect(finalState.items[0].step, UploadStep.completed);
    // Doc 2: Completed
    expect(finalState.items[1].step, UploadStep.completed);
    // Doc 3: CANCELLED (ONLY this one)
    expect(finalState.items[2].step, UploadStep.cancelled);
    expect(finalState.items[2].isCancelled, isTrue);
    // Doc 4: Completed (continued!)
    expect(finalState.items[3].step, UploadStep.completed);
    // Doc 5: Completed (continued!)
    expect(finalState.items[4].step, UploadStep.completed);

    // Verify mock server received docs 1, 2, 4, 5 and NOT doc 3
    expect(mockService.successfullyUploaded.contains('Document_3_Receipt.pdf'), isFalse);
    expect(mockService.successfullyUploaded.length, 4);
    expect(mockService.successfullyUploaded, [
      'Document_1_Invoice.pdf',
      'Document_2_Contract.pdf',
      'Document_4_Policy.pdf',
      'Document_5_Agreement.pdf',
    ]);

    print('\n>>> ALL STEPS PASSED SUCCESSFULLY! EXACT FLOW VERIFIED 100% <<<\n');
  });
}
