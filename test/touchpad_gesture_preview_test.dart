import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/screens/admin/admin_documents_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dummyBytes = Uint8List.fromList(const [
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
    0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 65, 84,
    120, 156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130
  ]);

  final mockDoc = ProjectDocumentModel(
    id: 999,
    docUniqueId: 'DOC-GESTURE-TEST',
    documentTypeId: 1,
    documentTypeName: 'Test Agreement',
    title: 'Touchpad Gesture Test Doc',
    originalFilename: 'test_doc.pdf',
    fileSizeBytes: 10240,
    mimeType: 'application/pdf',
    status: 'Completed',
    extractedData: const {'doc_date': '2026-09-13', 'total_amount': '5000'},
    confidenceScores: const {'doc_date': 0.99},
    aiProvider: 'Test OCR',
    rawOcrText: 'Touchpad gesture enhancement test content',
    fieldsSchema: const [],
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  Widget buildTestWidget() {
    return ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1200,
            height: 900,
            child: DocumentViewModal(doc: mockDoc, initialPreviewBytes: dummyBytes),
          ),
        ),
      ),
    );
  }

  testWidgets('Touchpad pinch/spread and scroll gestures in Document Preview', (tester) async {
    tester.binding.window.physicalSizeTestValue = const Size(1400, 1000);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(() {
      tester.binding.window.clearPhysicalSizeTestValue();
      tester.binding.window.clearDevicePixelRatioTestValue();
    });

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Verify initial zoom badge shows 100%
    expect(find.text('100%'), findsOneWidget);

    // Find the preview area Listener
    final listenerFinder = find.descendant(
      of: find.byType(Dialog),
      matching: find.byWidgetPredicate((w) =>
          w is Listener &&
          w.onPointerSignal != null &&
          w.onPointerPanZoomUpdate != null),
    );
    expect(listenerFinder, findsOneWidget);

    final listenerCenter = tester.getCenter(listenerFinder);

    // ── 1. Two-finger normal drag/scroll does NOT change zoom ──
    tester.binding.handlePointerEvent(PointerPanZoomStartEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // Normal pan with scale == 1.0 (scroll/drag)
    tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
      position: listenerCenter + const Offset(0, 40),
      pan: const Offset(0, 40),
      scale: 1.0,
      device: 1,
    ));
    await tester.pump();

    // Zoom must still be exactly 100%
    expect(find.text('100%'), findsOneWidget);

    tester.binding.handlePointerEvent(PointerPanZoomEndEvent(
      position: listenerCenter + const Offset(0, 40),
      device: 1,
    ));
    await tester.pump();

    // ── 2. Two-finger spread (pinch-out) → Zoom In ──
    tester.binding.handlePointerEvent(PointerPanZoomStartEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // Spread apart: scale = 1.5 (150%)
    tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
      position: listenerCenter,
      scale: 1.5,
      device: 1,
    ));
    await tester.pump();

    expect(find.text('150%'), findsOneWidget);

    tester.binding.handlePointerEvent(PointerPanZoomEndEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // ── 3. Two-finger pinch (pinch-in) → Zoom Out ──
    tester.binding.handlePointerEvent(PointerPanZoomStartEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // Pinch together: scale = 0.8 / 1.5 (1.5 * (0.8 / 1.5) = 0.8 -> 80%)
    tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
      position: listenerCenter,
      scale: 0.8 / 1.5,
      device: 1,
    ));
    await tester.pump();

    expect(find.text('80%'), findsOneWidget);

    tester.binding.handlePointerEvent(PointerPanZoomEndEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // ── 4. Max Zoom Limit (3.0 / 300%) ──
    tester.binding.handlePointerEvent(PointerPanZoomStartEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // Attempt infinite zoom: scale = 10.0
    tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
      position: listenerCenter,
      scale: 10.0,
      device: 1,
    ));
    await tester.pump();

    // Clamped at 300%
    expect(find.text('300%'), findsOneWidget);

    tester.binding.handlePointerEvent(PointerPanZoomEndEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // ── 5. Min Zoom Limit (0.5 / 50%) ──
    tester.binding.handlePointerEvent(PointerPanZoomStartEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // Attempt zero zoom: scale = 0.01
    tester.binding.handlePointerEvent(PointerPanZoomUpdateEvent(
      position: listenerCenter,
      scale: 0.01,
      device: 1,
    ));
    await tester.pump();

    // Clamped at 50%
    expect(find.text('50%'), findsOneWidget);

    tester.binding.handlePointerEvent(PointerPanZoomEndEvent(
      position: listenerCenter,
      device: 1,
    ));
    await tester.pump();

    // ── 6. Reset Zoom Button (100%) ──
    final resetBtn = find.byTooltip('Fit / Reset 100%');
    expect(resetBtn, findsOneWidget);
    await tester.tap(resetBtn);
    await tester.pump();

    expect(find.text('100%'), findsOneWidget);

    // ── 7. Zoom In (+) Button ──
    final zoomInBtn = find.byTooltip('Zoom In (+)');
    expect(zoomInBtn, findsOneWidget);
    await tester.tap(zoomInBtn);
    await tester.pump();

    expect(find.text('125%'), findsOneWidget);

    // ── 8. Zoom Out (-) Button ──
    final zoomOutBtn = find.byTooltip('Zoom Out (-)');
    expect(zoomOutBtn, findsOneWidget);
    await tester.tap(zoomOutBtn);
    await tester.pump();

    expect(find.text('100%'), findsOneWidget);

    // ── 9. Smooth Ctrl + Scroll Wheel Zoom ──
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    // Scroll up (negative delta.dy -> zoom in)
    final testMouse = TestPointer(2, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(testMouse.hover(listenerCenter));
    await tester.sendEventToBinding(testMouse.scroll(const Offset(0, -100)));
    await tester.pump();

    // factor = 1.0 - (-100 * 0.0015) = 1.15 -> 115%
    expect(find.text('115%'), findsOneWidget);

    // Release Ctrl key
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    // Normal wheel scroll without Ctrl should NOT change zoom
    await tester.sendEventToBinding(testMouse.scroll(const Offset(0, 100)));
    await tester.pump();

    expect(find.text('115%'), findsOneWidget);
  });
}
