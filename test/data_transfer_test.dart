import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/services/document_transfer_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Data Transfer (.apexdata) Service Tests', () {
    test('ImportValidationResult model handles missing or default values cleanly', () {
      final res = ImportValidationResult(isValid: false, errorMessage: 'Failed');
      expect(res.isValid, isFalse);
      expect(res.totalDocuments, equals(0));
      expect(res.totalFiles, equals(0));
      expect(res.newCount, equals(0));
      expect(res.existingCount, equals(0));
      expect(res.conflictCount, equals(0));
      expect(res.errorMessage, equals('Failed'));
    });

    test('ImportExecutionResult model handles success state accurately', () {
      final exec = ImportExecutionResult(
        success: true,
        importedCount: 5,
        skippedCount: 2,
        conflictCount: 0,
        filesCopiedCount: 5,
        backupPath: 'C:/backups/test.db',
      );
      expect(exec.success, isTrue);
      expect(exec.importedCount, equals(5));
      expect(exec.skippedCount, equals(2));
      expect(exec.conflictCount, equals(0));
      expect(exec.filesCopiedCount, equals(5));
      expect(exec.backupPath, contains('test.db'));
    });
  });
}
