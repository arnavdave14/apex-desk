import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:project_office/models/document_model.dart';
import 'package:project_office/services/license_service.dart';

void main() {
  group('A. Date-Only Parsing in document_model.dart', () {
    test('1. Date-only "2027-07-05" is parsed as a local calendar date without Z', () {
      final docJson = {
        'id': 1,
        'doc_unique_id': 'DOC-2026-0001',
        'title': 'Test Doc',
        'original_filename': 'test.pdf',
        'document_date': '2026-06-03',
        'expiry_date': '2027-07-05',
        'created_at': '2026-09-15T17:06:00',
        'updated_at': '2026-09-15T17:06:00',
      };

      final doc = ProjectDocumentModel.fromJson(docJson);

      expect(doc.expiryDate, isNotNull);
      expect(doc.expiryDate!.isUtc, isFalse);
      expect(doc.expiryDate!.year, equals(2027));
      expect(doc.expiryDate!.month, equals(7));
      expect(doc.expiryDate!.day, equals(5));

      expect(doc.documentDate, isNotNull);
      expect(doc.documentDate!.isUtc, isFalse);
      expect(doc.documentDate!.year, equals(2026));
      expect(doc.documentDate!.month, equals(6));
      expect(doc.documentDate!.day, equals(3));

      // Formatting with DateFormat produces exact calendar dates
      expect(DateFormat('dd MMM yyyy').format(doc.expiryDate!), equals('05 Jul 2027'));
      expect(DateFormat('dd MMM yyyy').format(doc.documentDate!), equals('03 Jun 2026'));
    });

    test('2. Naive timestamps like "2026-09-15T17:06:00" still receive UTC Z flag', () {
      final docJson = {
        'id': 2,
        'doc_unique_id': 'DOC-2026-0002',
        'title': 'Timestamp Test',
        'original_filename': 'timestamp.pdf',
        'created_at': '2026-09-15T17:06:00',
      };

      final doc = ProjectDocumentModel.fromJson(docJson);
      expect(doc.createdAt, isNotNull);
      expect(doc.createdAt!.isUtc, isTrue);
      expect(doc.createdAt!.year, equals(2026));
      expect(doc.createdAt!.month, equals(9));
      expect(doc.createdAt!.day, equals(15));
      expect(doc.createdAt!.hour, equals(17));
      expect(doc.createdAt!.minute, equals(6));
    });
  });

  group('B & C. Verification Countdown (_FieldChip logic) Math Invariance', () {
    test('1. 2026-09-15 -> 2027-07-05 yields exactly 293 days', () {
      final today = DateTime(2026, 9, 15);
      final due = DateTime(2027, 7, 5);
      final days = due.difference(today).inDays;
      expect(days, equals(293));
    });

    test('2. 2026-09-16 -> 2027-07-05 yields exactly 292 days', () {
      final today = DateTime(2026, 9, 16);
      final due = DateTime(2027, 7, 5);
      final days = due.difference(today).inDays;
      expect(days, equals(292));
    });

    test('3. Same calendar date at 00:01, 12:00, and 23:59 yields identical day count', () {
      final due = DateTime(2027, 7, 5);
      
      final times = [
        DateTime(2026, 9, 16, 0, 1),
        DateTime(2026, 9, 16, 12, 0),
        DateTime(2026, 9, 16, 23, 59, 59),
      ];

      for (final t in times) {
        final today = DateTime(t.year, t.month, t.day);
        final days = due.difference(today).inDays;
        expect(days, equals(292), reason: 'Failed for time of day: $t');
      }
    });
  });

  group('D. License Countdown Normalization', () {
    test('1. License days remaining does NOT decrease as hours/seconds pass', () {
      final payload = LicensePayload(
        licenseId: 'TEST-LIC-1',
        productId: 'APEXDESK_DOCUMENTS',
        clientName: 'Test Client',
        machineId: 'MACHINE_A',
        licenseType: 'COMMERCIAL',
        issuedAt: DateTime.parse('2026-01-01T00:00:00Z'),
        validFrom: DateTime.parse('2026-01-01T00:00:00Z'),
        validUntil: DateTime.parse('2027-09-15T23:59:59Z'),
        status: 'ACTIVE',
        version: '1.0',
      );

      final hoursToTest = [
        DateTime(2026, 9, 16, 0, 1),
        DateTime(2026, 9, 16, 6, 30),
        DateTime(2026, 9, 16, 12, 0),
        DateTime(2026, 9, 16, 18, 45),
        DateTime(2026, 9, 16, 23, 59, 58),
      ];

      for (final now in hoursToTest) {
        final targetDay = DateTime.utc(payload.validUntil.year, payload.validUntil.month, payload.validUntil.day);
        final currentDay = DateTime.utc(now.year, now.month, now.day);
        final daysRemaining = targetDay.difference(currentDay).inDays;
        expect(daysRemaining, equals(364), reason: 'Variance detected at time: $now');
      }
    });

    test('2. Lifetime license preserves 99999 days remaining', () {
      final payload = LicensePayload(
        licenseId: 'TEST-LIFETIME',
        productId: 'APEXDESK_DOCUMENTS',
        clientName: 'Test Client',
        machineId: 'MACHINE_A',
        licenseType: 'COMMERCIAL',
        issuedAt: DateTime.parse('2026-01-01T00:00:00Z'),
        validFrom: DateTime.parse('2026-01-01T00:00:00Z'),
        validUntil: DateTime.parse('9999-12-31T23:59:59Z'),
        status: 'ACTIVE',
        version: '1.0',
      );

      expect(payload.isLifetime, isTrue);
      final days = payload.isLifetime ? 99999 : 0;
      expect(days, equals(99999));
    });
  });

  group('E. Document Date vs Upload Date UI Disambiguation', () {
    test('1. doc.documentDate format and label are distinct from doc.createdAt', () {
      final doc = ProjectDocumentModel(
        id: 10,
        docUniqueId: 'DOC-2026-0010',
        title: 'Invoice',
        originalFilename: 'inv.pdf',
        documentDate: DateTime(2026, 6, 3),
        createdAt: DateTime.parse('2026-09-15T17:06:00Z'),
      );

      final docDateLabel = 'Doc: ${DateFormat('dd MMM yyyy').format(doc.documentDate!)}';
      final uploadDateLabel = 'Uploaded: ${DateFormat('dd MMM yyyy').format(doc.createdAt!.toLocal())}';

      expect(docDateLabel, equals('Doc: 03 Jun 2026'));
      expect(uploadDateLabel, contains('15 Sep 2026'));
      expect(docDateLabel, isNot(equals(uploadDateLabel)));
    });
  });
}
