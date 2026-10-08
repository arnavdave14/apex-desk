import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/providers/document_provider.dart';
import 'package:project_office/providers/license_provider.dart';
import 'package:project_office/providers/document_auth_provider.dart';
import 'package:project_office/services/license_service.dart';
import 'package:project_office/screens/admin/admin_documents_screen.dart';
import 'package:project_office/services/document_service.dart';
import 'package:project_office/theme/app_colors.dart';

class FakeLicenseNotifier extends LicenseNotifier {
  static final _activeResult = LicenseValidationResult(
    isValid: true,
    state: LicenseStatusState.active,
    errorMessage: '',
  );

  FakeLicenseNotifier() : super();

  @override
  Future<LicenseValidationResult> checkLicense() async {
    state = LicenseState(isChecking: false, validationResult: _activeResult);
    return _activeResult;
  }
}

class FakeDocumentAuthNotifier extends DocumentAuthNotifier {
  FakeDocumentAuthNotifier() : super();

  @override
  Future<bool> checkSavedSession() async {
    state = const DocumentAuthState(
      isAuthenticated: true,
      isChecking: false,
    );
    return true;
  }
}

class MockSelectionDocumentService extends DocumentService {
  List<ProjectDocumentModel> mockDocs = [];
  List<int> lastBulkDeletedIds = [];

  MockSelectionDocumentService(this.mockDocs);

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
      'total': mockDocs.length,
      'filtered_total': mockDocs.length,
      'items': mockDocs,
    };
  }

  @override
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
    return mockDocs.map((d) => d.id).toList();
  }

  @override
  Future<Map<String, dynamic>> bulkDeleteDocuments(List<int> documentIds) async {
    lastBulkDeletedIds = List.from(documentIds);
    mockDocs.removeWhere((d) => documentIds.contains(d.id));
    return {
      'deleted_count': documentIds.length,
      'deleted_ids': documentIds,
      'skipped_active_ids': <int>[],
    };
  }

  @override
  Future<bool> deleteDocument(int docId) async {
    mockDocs.removeWhere((d) => d.id == docId);
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<ProjectDocumentModel> generateTestDocs(int count) {
    return List.generate(count, (i) {
      final id = 100 + i;
      return ProjectDocumentModel(
        id: id,
        docUniqueId: 'DOC-2026-$id',
        documentTypeId: 1,
        documentTypeName: 'Test Agreement',
        title: 'Agreement Document #$id',
        originalFilename: 'agreement_$id.pdf',
        fileSizeBytes: 20480,
        mimeType: 'application/pdf',
        status: i == 0 ? 'Completed' : (i == 1 ? 'Needs Review' : 'Completed'),
        extractedData: {'doc_date': '2026-09-13', 'total_amount': '${(i + 1) * 1000}'},
        confidenceScores: const {'doc_date': 0.95},
        aiProvider: 'Test OCR',
        rawOcrText: 'Sample raw OCR text for doc $id',
        fieldsSchema: const [],
        createdAt: DateTime.now().subtract(Duration(hours: i)),
        updatedAt: DateTime.now(),
      );
    });
  }

  testWidgets('Multiple Selection & Bulk Deletion Workflow Complete Test', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testDocs = generateTestDocs(6);
    final mockService = MockSelectionDocumentService(testDocs);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          documentServiceProvider.overrideWithValue(mockService),
          licenseProvider.overrideWith((ref) => FakeLicenseNotifier()),
          documentAuthProvider.overrideWith((ref) => FakeDocumentAuthNotifier()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AdminDocumentsScreen(initialTabIndex: 1),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // ── TEST A: Normal UI — Selection checkboxes NOT visible ──
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.activeColor == AppColors.primary), findsNothing);
    expect(find.text('Agreement Document #100'), findsOneWidget);
    expect(find.text('Agreement Document #101'), findsOneWidget);

    // ── TEST B: Double-click a card opens "Choose an action" popup ──
    final firstCard = find.text('Agreement Document #100');
    expect(firstCard, findsOneWidget);

    await tester.tap(firstCard);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(firstCard);
    await tester.pumpAndSettle();

    expect(find.text('Choose an action'), findsOneWidget);

    // ── TEST C: Popup actions — Verify all 7 actions exist ──
    expect(find.text('View'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Reprocess'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Multiple Selection'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    // ── TEST D: Multiple Selection — Closes popup, enters Selection Mode, auto-selects originating document ──
    final multipleSelectionBtn = find.text('Multiple Selection');
    expect(multipleSelectionBtn, findsOneWidget);
    await tester.tap(multipleSelectionBtn);
    await tester.pumpAndSettle();

    // Popup is closed
    expect(find.text('Choose an action'), findsNothing);

    // Selection toolbar is visible with "1 Selected"
    expect(find.text('1 Selected'), findsOneWidget);
    expect(find.text('Delete (1)'), findsOneWidget);
    expect(find.text('Select All'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    // Checkboxes are now visible on cards
    expect(find.byType(Checkbox), findsWidgets);

    // Check that card #100 is selected (checkbox is true)
    final checkboxes = tester.widgetList<Checkbox>(find.byType(Checkbox)).toList();
    expect(checkboxes.any((cb) => cb.value == true), isTrue);

    // ── TEST E: Select 4 more cards → exactly 5 selected ──
    // In Selection Mode, tapping card toggles selection
    await tester.tap(find.text('Agreement Document #101'));
    await tester.pumpAndSettle();
    expect(find.text('2 Selected'), findsOneWidget);

    await tester.tap(find.text('Agreement Document #102'));
    await tester.pumpAndSettle();
    expect(find.text('3 Selected'), findsOneWidget);

    await tester.tap(find.text('Agreement Document #103'));
    await tester.pumpAndSettle();
    expect(find.text('4 Selected'), findsOneWidget);

    await tester.tap(find.text('Agreement Document #104'));
    await tester.pumpAndSettle();
    expect(find.text('5 Selected'), findsOneWidget);
    expect(find.text('Delete (5)'), findsOneWidget);

    // ── TEST F: Deselect one document → 4 Selected, Delete (4) ──
    await tester.tap(find.text('Agreement Document #104'));
    await tester.pumpAndSettle();
    expect(find.text('4 Selected'), findsOneWidget);
    expect(find.text('Delete (4)'), findsOneWidget);

    // Re-select #104 to have 5 selected again
    await tester.tap(find.text('Agreement Document #104'));
    await tester.pumpAndSettle();
    expect(find.text('5 Selected'), findsOneWidget);
    expect(find.text('Delete (5)'), findsOneWidget);

    // ── TEST G: Cancel Selection Mode — Clears selection, checkboxes & toolbar disappear ──
    final cancelBtn = find.widgetWithText(OutlinedButton, 'Cancel');
    expect(cancelBtn, findsOneWidget);
    await tester.tap(cancelBtn);
    await tester.pumpAndSettle();

    // Checkboxes and toolbar disappear completely
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.activeColor == AppColors.primary), findsNothing);
    expect(find.text('5 Selected'), findsNothing);
    expect(find.text('Select All'), findsNothing);

    // Re-enter selection mode via double tap on doc #100
    await tester.tap(firstCard);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(firstCard);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Multiple Selection'));
    await tester.pumpAndSettle();
    expect(find.text('1 Selected'), findsOneWidget);

    // Select #101, #102, #103, #104 (5 total: 100, 101, 102, 103, 104)
    await tester.tap(find.text('Agreement Document #101'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agreement Document #102'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agreement Document #103'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agreement Document #104'));
    await tester.pumpAndSettle();
    expect(find.text('5 Selected'), findsOneWidget);

    // ── TEST H: Delete Confirmation Modal ──
    final delete5Btn = find.text('Delete (5)');
    expect(delete5Btn, findsOneWidget);
    await tester.tap(delete5Btn);
    await tester.pumpAndSettle();

    // Dialog appears with confirmation
    expect(find.text('Delete 5 documents?'), findsOneWidget);
    expect(find.text('Delete 5'), findsOneWidget);

    // Tap Cancel on dialog: does NOT delete, keeps selection
    final dialogCancelBtn = find.widgetWithText(TextButton, 'Cancel');
    expect(dialogCancelBtn, findsOneWidget);
    await tester.tap(dialogCancelBtn);
    await tester.pumpAndSettle();

    // Dialog closed, still 5 Selected
    expect(find.text('Delete 5 documents?'), findsNothing);
    expect(find.text('5 Selected'), findsOneWidget);

    // Now click Delete (5) and confirm deletion
    await tester.tap(find.text('Delete (5)'));
    await tester.pumpAndSettle();

    final confirmDeleteBtn = find.widgetWithText(FilledButton, 'Delete 5');
    expect(confirmDeleteBtn, findsOneWidget);
    await tester.tap(confirmDeleteBtn);
    await tester.pumpAndSettle();

    // Verify mockService received the exact 5 IDs (100, 101, 102, 103, 104)
    expect(mockService.lastBulkDeletedIds.length, equals(5));
    expect(mockService.lastBulkDeletedIds, containsAll([100, 101, 102, 103, 104]));

    // ── TEST I: Unselected Safety — Document #105 remained untouched ──
    expect(mockService.lastBulkDeletedIds.contains(105), isFalse);
    expect(mockService.mockDocs.any((d) => d.id == 105), isTrue);

    // Selection mode was exited automatically after bulk deletion
    expect(find.byWidgetPredicate((w) => w is Checkbox && w.activeColor == AppColors.primary), findsNothing);
    expect(find.text('1 Selected'), findsNothing);
  });
}
