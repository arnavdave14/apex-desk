import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/providers/document_provider.dart';

void main() {
  group('ProjectDocumentModel Tests', () {
    test('Correctly deserializes from JSON with projectId and projectName', () {
      final json = {
        'id': 101,
        'title': 'System Specs',
        'original_filename': 'specs.pdf',
        'file_size_bytes': 2097152,
        'mime_type': 'application/pdf',
        'status': 'Completed',
        'project_id': 42,
        'project_name': 'Alpha Portal',
        'uploaded_by_id': 7,
        'uploaded_by_name': 'Pratham',
        'created_at': '2026-09-27T11:42:00',
      };

      final doc = ProjectDocumentModel.fromJson(json);

      expect(doc.id, 101);
      expect(doc.title, 'System Specs');
      expect(doc.originalFilename, 'specs.pdf');
      expect(doc.fileExtension, 'pdf');
      expect(doc.projectId, 42);
      expect(doc.projectName, 'Alpha Portal');
      expect(doc.uploadedById, 7);
      expect(doc.uploadedByName, 'Pratham');
      expect(doc.isImage, false);
      expect(doc.fileSizeFormatted, '2.00 MB');
    });

    test('ProjectDocumentFilterState copies correctly with new values', () {
      const state = ProjectDocumentFilterState(
        searchQuery: 'specs',
        status: 'Completed',
      );

      final updated = state.copyWith(
        searchQuery: 'requirements',
        uploadedById: () => 7,
        uploadedBy: () => 'Pratham',
      );

      expect(updated.searchQuery, 'requirements');
      expect(updated.status, 'Completed');
      expect(updated.uploadedById, 7);
      expect(updated.uploadedBy, 'Pratham');
    });
  });
}
