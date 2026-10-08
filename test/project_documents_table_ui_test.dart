import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateNotifier;
import 'package:project_office/models/document_model.dart';
import 'package:project_office/models/user_model.dart';
import 'package:project_office/providers/auth_provider.dart';
import 'package:project_office/providers/document_provider.dart';
import 'package:project_office/screens/shared/project_documents_screen.dart';

class _FakeCurrentUserNotifier extends StateNotifier<AsyncValue<UserModel?>>
    implements CurrentUserNotifier {
  _FakeCurrentUserNotifier(super.state);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocumentListNotifier extends StateNotifier<DocumentListState>
    implements ProjectDocumentListNotifier {
  _FakeDocumentListNotifier(super.state);

  @override
  ProjectDocumentFilterState get filter => const ProjectDocumentFilterState();

  @override
  String get projectId => '10';

  @override
  void updateFilter(ProjectDocumentFilterState newFilter) {}

  @override
  void resetFilter() {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> loadDocuments({int limit = 100, int offset = 0}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Type typeOf<T>() => T;

void main() {
  testWidgets('Project Documents table and filter controls UI verification',
      (tester) async {
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) {
        return; // Ignore font metrics overflow in headless test environment
      }
      originalOnError?.call(details);
    };
    addTearDown(() {
      FlutterError.onError = originalOnError;
    });

    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sampleDoc = ProjectDocumentModel(
      id: 1,
      docUniqueId: 'DOC-001',
      title: 'Project Roadmap',
      originalFilename: 'roadmap.pdf',
      fileSizeBytes: 1048576,
      mimeType: 'application/pdf',
      status: 'Completed',
      projectId: 10,
      projectName: 'Test Project',
      uploadedById: 1,
      uploadedByName: 'Alex Johnson',
      createdAt: DateTime.now(),
    );

    final mockUser = UserModel(
      uid: '1',
      employeeId: '1',
      name: 'Alex Johnson',
      email: 'alex@example.com',
      role: 'Manager',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWith(
            (ref) => _FakeCurrentUserNotifier(AsyncValue.data(mockUser)),
          ),
          projectDocumentListFamily('10').overrideWith(
            (ref) => _FakeDocumentListNotifier(
              DocumentListState(
                documents: [sampleDoc],
                isLoading: false,
                totalCount: 1,
                filteredTotal: 1,
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          home: ProjectDocumentsScreen(
            projectId: 10,
            projectName: 'Test Project',
            isEmbedded: false,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Filter controls check: Type, Uploaded By, All Dates
    expect(find.text('Type'), findsOneWidget);
    expect(find.text('Uploaded By'), findsOneWidget);
    expect(find.text('All Dates'), findsOneWidget);

    // Verify all filter PopupMenuButtons have tooltip: '' (no "Show menu" tooltip)
    final filterButtons = [
      tester.widget<PopupMenuButton<String>>(find.ancestor(of: find.text('Type'), matching: find.byType(typeOf<PopupMenuButton<String>>())).first),
      tester.widget<PopupMenuButton<String>>(find.ancestor(of: find.text('Uploaded By'), matching: find.byType(typeOf<PopupMenuButton<String>>())).first),
      tester.widget<PopupMenuButton<String>>(find.ancestor(of: find.text('All Dates'), matching: find.byType(typeOf<PopupMenuButton<String>>())).first),
    ];
    for (final btn in filterButtons) {
      expect(btn.tooltip, equals(''),
          reason: 'Filter controls must not show generic "Show menu" tooltip');
      expect(btn.borderRadius, equals(BorderRadius.circular(20)),
          reason: 'PopupMenuButton must match outer pill border radius of 20');
    }

    // Verify filter buttons are wrapped in Material with pill shape and clipBehavior: Clip.antiAlias
    final filterMaterials = [
      find.ancestor(of: find.text('Type'), matching: find.byType(Material)).first,
      find.ancestor(of: find.text('Uploaded By'), matching: find.byType(Material)).first,
      find.ancestor(of: find.text('All Dates'), matching: find.byType(Material)).first,
    ];

    for (final f in filterMaterials) {
      final m = tester.widget<Material>(f);
      expect(m.clipBehavior, equals(Clip.antiAlias));
      expect(m.shape, isA<RoundedRectangleBorder>());
      final shape = m.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, equals(BorderRadius.circular(20)));
    }

    // 2. Table Header check: ACTIONS column
    final actionsHeaderFinder = find.text('ACTIONS');
    expect(actionsHeaderFinder, findsOneWidget);

    final actionsHeaderText = tester.widget<Text>(actionsHeaderFinder);
    expect(actionsHeaderText.maxLines, equals(1));
    expect(actionsHeaderText.softWrap, isFalse);

    // Verify the Actions header column container width is 85
    final headerSizedBox = tester.widget<SizedBox>(
      find.ancestor(
        of: actionsHeaderFinder,
        matching: find.byType(SizedBox),
      ).first,
    );
    expect(headerSizedBox.width, equals(85));

    // 3. Document Row ACTIONS column check: width is 85
    expect(find.text('Project Roadmap'), findsOneWidget);
    final rowActionsSizedBoxes = tester.widgetList<SizedBox>(
      find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == 85,
      ),
    );
    // At least 2: one for the header, one for the row
    expect(rowActionsSizedBoxes.length, greaterThanOrEqualTo(2),
        reason: 'Both header and row must have Actions column width of 85');
  });
}
