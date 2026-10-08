import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/services/search_service.dart';

void main() {
  group('SearchService Unit Tests', () {
    test('SearchService returns empty list when query is empty or whitespace', () async {
      final service = SearchService();
      final resultsEmpty = await service.search('', isAdmin: true);
      expect(resultsEmpty, isEmpty);

      final resultsWhitespace = await service.search('   ', isAdmin: false);
      expect(resultsWhitespace, isEmpty);
    });

    test('SearchResultItem maps properties accurately to Map', () {
      const item = SearchResultItem(
        title: 'Project Alpha',
        subtitle: 'Code: PRJ-001 • In Progress',
        icon: null,
        route: '/employee/projects',
        category: 'PROJECTS',
        score: 75,
        metadata: {'id': '101'},
      );

      final map = item.toMap();
      expect(map['title'], equals('Project Alpha'));
      expect(map['subtitle'], equals('Code: PRJ-001 • In Progress'));
      expect(map['route'], equals('/employee/projects'));
      expect(map['category'], equals('PROJECTS'));
      expect(map['score'], equals(75));
      expect(map['metadata'], isNotNull);
      expect((map['metadata'] as Map)['id'], equals('101'));
    });
  });
}
