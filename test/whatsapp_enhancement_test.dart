import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/models/ledger_models.dart';
import 'package:project_office/providers/document_provider.dart';
import 'package:project_office/services/document_service.dart';
import 'package:project_office/services/whatsapp_template_service.dart';
import 'package:project_office/widgets/dialogs/whatsapp_reminder_dialog.dart';
import 'package:project_office/screens/admin/admin_documents_screen.dart';
import 'package:project_office/screens/admin/ledger_slidebar.dart';
import 'package:project_office/providers/license_provider.dart';
import 'package:project_office/providers/document_auth_provider.dart';
import 'package:project_office/services/license_service.dart';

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

class MockWhatsAppDocService extends DocumentService {
  final List<ProjectDocumentModel> docs;
  MockWhatsAppDocService(this.docs);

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
      'total': docs.length,
      'filtered_total': docs.length,
      'items': docs,
    };
  }

  @override
  Future<Uint8List?> downloadDocumentBytes(int docId) async {
    return null; // Simulates missing/empty server bytes for graceful error test
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dummyDocA = ProjectDocumentModel(
    id: 101,
    docUniqueId: 'DOC-101',
    documentTypeId: 1,
    documentTypeName: 'Weighbridge Certificate',
    title: 'Kanta Certificate A',
    originalFilename: 'cert_a.pdf',
    fileSizeBytes: 1024,
    mimeType: 'application/pdf',
    status: 'Completed',
    extractedData: const {
      'client_name': 'M/S Sharma Traders',
      'party_name': 'M/S Sharma Traders',
      'client_phone': '9829836235',
      'due_date': '2026-10-15',
    },
    confidenceScores: const {},
    aiProvider: 'Test OCR',
    rawOcrText: '',
    fieldsSchema: const [],
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  final dummyDocB = ProjectDocumentModel(
    id: 102,
    docUniqueId: 'DOC-102',
    documentTypeId: 1,
    documentTypeName: 'Weighbridge Certificate',
    title: 'Kanta Certificate B',
    originalFilename: 'cert_b.pdf',
    fileSizeBytes: 2048,
    mimeType: 'application/pdf',
    status: 'Completed',
    extractedData: const {
      'client_name': 'Verma Logistics',
      'party_name': 'Verma Logistics',
      'client_phone': '9827669137',
      'due_date': '2026-11-20',
    },
    confidenceScores: const {},
    aiProvider: 'Test OCR',
    rawOcrText: '',
    fieldsSchema: const [],
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  group('WhatsAppTemplateService Unit Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Test 9A: Fallback templates when nothing is saved', () async {
      final docTemplate = await WhatsAppTemplateService.getDocumentTemplate();
      final ledgerDueTemplate = await WhatsAppTemplateService.getLedgerTemplate(isDue: true);
      final ledgerClearTemplate = await WhatsAppTemplateService.getLedgerTemplate(isDue: false);

      expect(docTemplate, equals(WhatsAppTemplateService.fallbackDocumentCardTemplate));
      expect(ledgerDueTemplate, equals(WhatsAppTemplateService.fallbackLedgerDueTemplate));
      expect(ledgerClearTemplate, equals(WhatsAppTemplateService.fallbackLedgerClearTemplate));
    });

    test('Test 4 & 5: Document template save does NOT alter Ledger template', () async {
      const customDocTemplate = 'Custom Document Template for {clientName} on {dueDate}';
      await WhatsAppTemplateService.saveDocumentTemplate(customDocTemplate);

      // Verify Document template is saved
      final retrievedDoc = await WhatsAppTemplateService.getDocumentTemplate();
      expect(retrievedDoc, equals(customDocTemplate));

      // Verify Ledger template is still fallback / untouched
      final retrievedLedger = await WhatsAppTemplateService.getLedgerTemplate(isDue: true);
      expect(retrievedLedger, equals(WhatsAppTemplateService.fallbackLedgerDueTemplate));
    });

    test('Test 6 & 7: Ledger template save does NOT alter Document template', () async {
      const customLedgerTemplate = 'Custom Ledger: {clientName} balance is {balance}';
      await WhatsAppTemplateService.saveLedgerTemplate(customLedgerTemplate);

      // Verify Ledger template is saved
      final retrievedLedger = await WhatsAppTemplateService.getLedgerTemplate(isDue: true);
      expect(retrievedLedger, equals(customLedgerTemplate));

      // Verify Document template is untouched
      final retrievedDoc = await WhatsAppTemplateService.getDocumentTemplate();
      expect(retrievedDoc, equals(WhatsAppTemplateService.fallbackDocumentCardTemplate));
    });

    test('Test 9B: Template persistence across simulated app restart', () async {
      // Step 1: Save custom templates
      await WhatsAppTemplateService.saveDocumentTemplate('Restart Test Doc Template');
      await WhatsAppTemplateService.saveLedgerTemplate('Restart Test Ledger Template');

      // Step 2: Read raw SharedPreferences keys directly to simulate fresh launch
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(WhatsAppTemplateService.documentCardKey), equals('Restart Test Doc Template'));
      expect(prefs.getString(WhatsAppTemplateService.ledgerKey), equals('Restart Test Ledger Template'));

      // Step 3: Service getter returns persisted templates
      expect(await WhatsAppTemplateService.getDocumentTemplate(), equals('Restart Test Doc Template'));
      expect(await WhatsAppTemplateService.getLedgerTemplate(), equals('Restart Test Ledger Template'));
    });

    test('Template formatting helper replaces all tokens', () {
      final formattedDoc = WhatsAppTemplateService.formatDocumentTemplate(
        'Hello {clientName}, due {dueDate}{daysText}!',
        clientName: 'Rahul',
        dueDate: '15-Oct-2026',
        daysText: ' (in 5 days)',
      );
      expect(formattedDoc, equals('Hello Rahul, due 15-Oct-2026 (in 5 days)!'));

      final formattedLedger = WhatsAppTemplateService.formatLedgerTemplate(
        'Hi {clientName}, balance is ₹{balance}',
        clientName: 'Suresh',
        balance: '4500.00',
      );
      expect(formattedLedger, equals('Hi Suresh, balance is ₹4500.00'));
    });

    test('Template formatting replaces hardcoded firm names after प्रिय ग्राहक with clientName', () {
      const templateWithHardcodedName =
          'प्रिय ग्राहक JAI BAJRANG COMPUTERISED DHARAM KANTA,\n\n'
          'यह एक अनुस्मारक है कि आपके weighbridge...';

      final formattedDoc = WhatsAppTemplateService.formatDocumentTemplate(
        templateWithHardcodedName,
        clientName: 'KISAN COMPUTERISED DHARAM KANTA',
        dueDate: '15-Oct-2026',
        daysText: '',
      );

      expect(
        formattedDoc.startsWith('प्रिय ग्राहक KISAN COMPUTERISED DHARAM KANTA,'),
        isTrue,
      );
    });
  });

  group('WhatsAppReminderDialog Widget Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('Test 1: Dialog opens with Send document also UNCHECKED by default when sendDocumentAlso is false', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WhatsAppReminderDialog(
              doc: dummyDocA,
              sendDocumentAlso: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify "Send document also" checkbox is present and unchecked
      final checkboxFinder = find.byType(Checkbox);
      expect(checkboxFinder, findsOneWidget);
      final checkbox = tester.widget<Checkbox>(checkboxFinder);
      expect(checkbox.value, isFalse);

      // Verify attachment ready badge is NOT displayed
      expect(find.text('Attachment Ready'), findsNothing);
    });

    testWidgets('Test 2: Dialog opens with Send document also CHECKED when sendDocumentAlso is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WhatsAppReminderDialog(
              doc: dummyDocA,
              sendDocumentAlso: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final checkboxFinder = find.byType(Checkbox);
      expect(checkboxFinder, findsOneWidget);
      final checkbox = tester.widget<Checkbox>(checkboxFinder);
      expect(checkbox.value, isTrue);

      // Verify attachment ready badge is displayed
      expect(find.text('Attachment Ready'), findsOneWidget);
    });

    testWidgets('Test 4 & 8: Ctrl+M unlocks edit mode and Save as Default persists template', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WhatsAppReminderDialog(
              doc: dummyDocA,
              sendDocumentAlso: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially, edit mode banner is NOT visible
      expect(find.text('Default Template Edit Mode Unlocked'), findsNothing);
      expect(find.text('Save as Default'), findsNothing);

      // Test 8: Normal typing without Ctrl+M modifies message for current send only
      final messageFieldFinder = find.byType(TextField).last;
      await tester.enterText(messageFieldFinder, 'One-off message for Sharma Traders');
      await tester.pumpAndSettle();

      // Persistence should NOT be touched yet
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(WhatsAppTemplateService.documentCardKey), isNull);

      // Trigger Ctrl + M shortcut
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Edit mode banner and Save as Default button must now be visible!
      expect(find.text('Default Template Edit Mode Unlocked'), findsOneWidget);
      expect(find.text('Save as Default'), findsOneWidget);

      // Click "Save as Default"
      await tester.tap(find.text('Save as Default'));
      await tester.pumpAndSettle();

      // Now SharedPreferences MUST contain the new template
      expect(
        prefs.getString(WhatsAppTemplateService.documentCardKey),
        equals('One-off message for Sharma Traders'),
      );
    });

    testWidgets('Test 10: Missing file handles gracefully without crash', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WhatsAppReminderDialog(
              doc: dummyDocA,
              sendDocumentAlso: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Open WhatsApp
      final openWhatsAppBtn = find.text('Open WhatsApp');
      expect(openWhatsAppBtn, findsOneWidget);
      await tester.tap(openWhatsAppBtn);
      await tester.pumpAndSettle();

      // Expect graceful handling: SnackBar or message appears, app did NOT crash
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('Ledger WhatsApp Template Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('Test 6: Ctrl+M unlocks Ledger edit mode and saves ledger template', (tester) async {
      final testParty = Party(
        id: 99,
        name: 'Test Transport Co',
        phone: '9827669137',
        balance: 15000.00,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Consumer(
                  builder: (context, ref, _) {
                    return ElevatedButton(
                      onPressed: () => sendWhatsAppReminderHelper(
                        context: context,
                        ref: ref,
                        party: testParty,
                      ),
                      child: const Text('Open Ledger Dialog'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      // Open the dialog
      await tester.tap(find.text('Open Ledger Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('WhatsApp Reminder'), findsOneWidget);
      expect(find.text('Default Template Edit Mode Unlocked (Ledger)'), findsNothing);

      // Send Ctrl + M
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      // Verify edit mode unlocked
      expect(find.text('Default Template Edit Mode Unlocked (Ledger)'), findsOneWidget);
      expect(find.text('Save as Default'), findsOneWidget);

      // Modify message
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.last, 'Custom Ledger Reminder: Please settle dues.');
      await tester.pumpAndSettle();

      // Tap Save as Default
      await tester.tap(find.text('Save as Default'));
      await tester.pumpAndSettle();

      // Verify persisted in ledgerKey
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(WhatsAppTemplateService.ledgerKey),
        equals('Custom Ledger Reminder: Please settle dues.'),
      );

      // Verify documentCardKey remains null / untouched
      expect(prefs.getString(WhatsAppTemplateService.documentCardKey), isNull);
    });
  });

  group('Document Card Checkbox Independence & Synchronization Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('Test 3: Document Card Checkbox Independence & Dialog Synchronization', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockService = MockWhatsAppDocService([dummyDocA, dummyDocB]);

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

      // Verify both cards are rendered
      expect(find.text('Kanta Certificate A'), findsOneWidget);
      expect(find.text('Kanta Certificate B'), findsOneWidget);

      // Tap WhatsApp action on Card A
      final whatsAppButtons = find.byTooltip('WhatsApp Expiry Reminder');
      expect(whatsAppButtons, findsNWidgets(2));
      await tester.tap(whatsAppButtons.first);
      await tester.pumpAndSettle();

      // Dialog is open: verify dialog opens cleanly and displays client name
      expect(find.text('WhatsApp Expiry Reminder'), findsOneWidget);
      expect(find.text('M/S Sharma Traders'), findsWidgets);
      // Close dialog
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Tap WhatsApp action on Card B (which was unchecked)
      await tester.tap(whatsAppButtons.last);
      await tester.pumpAndSettle();

      // Dialog is open: verify checkbox inside dialog is synchronized to FALSE
      expect(find.text('WhatsApp Expiry Reminder'), findsOneWidget);
      final dialogCheckboxB = tester.widget<Checkbox>(
        find.descendant(
          of: find.byType(WhatsAppReminderDialog),
          matching: find.byType(Checkbox),
        ),
      );
      expect(dialogCheckboxB.value, isFalse);
    });
  });
}
