import 'package:flutter_test/flutter_test.dart';
import 'package:project_office/models/project_message_model.dart';

void main() {
  group('Project Chat Features & Model Tests', () {
    test('ProjectMessageModel correctly serializes and deserializes reactions & pinning', () {
      final json = {
        'id': 101,
        'project_id': 5,
        'sender_id': 12,
        'sender_name': 'Rahul Verma',
        'sender_employee_id': 'EMP002',
        'sender_role': 'EMPLOYEE',
        'message': 'Hello team! @Aman please check the documentation.',
        'message_type': 'TEXT',
        'is_pinned': true,
        'pinned_at': '2026-09-30T10:00:00Z',
        'pinned_by_name': 'Admin User',
        'reactions': {
          '👍': ['Rahul Verma', 'Aman Sharma'],
          '❤️': ['Priya']
        },
        'user_reactions': ['👍'],
        'created_at': '2026-09-30T09:30:00Z',
      };

      final msg = ProjectMessageModel.fromJson(json);

      expect(msg.id, 101);
      expect(msg.projectId, 5);
      expect(msg.senderName, 'Rahul Verma');
      expect(msg.isPinned, true);
      expect(msg.pinnedByName, 'Admin User');
      expect(msg.pinnedAt, isNotNull);
      expect(msg.reactions['👍'], ['Rahul Verma', 'Aman Sharma']);
      expect(msg.reactions['❤️'], ['Priya']);
      expect(msg.userReactions, ['👍']);

      // Test copyWith
      final updated = msg.copyWith(
        isPinned: false,
        reactions: {'🎉': ['Admin User']},
        userReactions: [],
      );

      expect(updated.isPinned, false);
      expect(updated.reactions['🎉'], ['Admin User']);
      expect(updated.userReactions.isEmpty, true);
    });

    test('Mention regex correctly matches @member references', () {
      const text = 'Hey @Rahul and @Aman_Sharma, please review @PR-102 today.';
      final regex = RegExp(r'(@[A-Za-z0-9_.\-\s]+?)(?=\s|$|[.,!?])');
      final matches = regex.allMatches(text).map((m) => m.group(0)).toList();

      expect(matches, contains('@Rahul'));
      expect(matches, contains('@Aman_Sharma'));
      expect(matches, contains('@PR-102'));
    });

    test('Typing user indicator formatting rules', () {
      String formatTyping(Set<String> users) {
        final list = users.toList();
        if (list.isEmpty) return '';
        if (list.length == 1) return '${list[0]} is typing...';
        if (list.length == 2) return '${list[0]} and ${list[1]} are typing...';
        return '${list[0]}, ${list[1]} and ${list.length - 2} others are typing...';
      }

      expect(formatTyping({'Rahul'}), 'Rahul is typing...');
      expect(formatTyping({'Rahul', 'Aman'}), 'Rahul and Aman are typing...');
      expect(formatTyping({'Rahul', 'Aman', 'Priya'}), 'Rahul, Aman and 1 others are typing...');
      expect(formatTyping({'Rahul', 'Aman', 'Priya', 'Dr. Shalini'}), 'Rahul, Aman and 2 others are typing...');
    });

    test('Date separator formatting', () {
      String formatDateSeparator(DateTime dt, DateTime now) {
        final today = DateTime(now.year, now.month, now.day);
        final yesterday = today.subtract(const Duration(days: 1));
        final msgDate = DateTime(dt.year, dt.month, dt.day);

        if (msgDate == today) return 'Today';
        if (msgDate == yesterday) return 'Yesterday';

        const months = [
          'January', 'February', 'March', 'April', 'May', 'June',
          'July', 'August', 'September', 'October', 'November', 'December'
        ];
        return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
      }

      final now = DateTime(2026, 9, 30, 14, 0);
      final todayMsg = DateTime(2026, 9, 30, 9, 15);
      final yesterdayMsg = DateTime(2026, 9, 29, 18, 30);
      final pastMsg = DateTime(2026, 9, 15, 11, 0);

      expect(formatDateSeparator(todayMsg, now), 'Today');
      expect(formatDateSeparator(yesterdayMsg, now), 'Yesterday');
      expect(formatDateSeparator(pastMsg, now), '15 September 2026');
    });
  });
}
