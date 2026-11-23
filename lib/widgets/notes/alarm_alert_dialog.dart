import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../models/personal_note_model.dart';
import '../../providers/notes_provider.dart';
import 'note_editor_dialog.dart';

class AlarmAlertDialog extends ConsumerWidget {
  final PersonalNoteModel note;

  const AlarmAlertDialog({super.key, required this.note});

  static Future<void> show(BuildContext context, PersonalNoteModel note) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlarmAlertDialog(note: note),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final timeStr = note.reminderTime != null
        ? DateFormat('hh:mm a').format(note.reminderTime!)
        : 'Now';

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.bellRing,
              color: Color(0xFFF59E0B),
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Alarm / Reminder Alert!',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                Text(
                  'Scheduled for $timeStr',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            note.reminderTitle ?? note.title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          if (note.content.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Text(
                note.content.length > 200 ? '${note.content.substring(0, 200)}...' : note.content,
                style: TextStyle(
                  fontFamily: note.isCode ? 'monospace' : null,
                  fontSize: 12.5,
                  height: 1.4,
                  color: note.isCode
                      ? const Color(0xFF38BDF8)
                      : (isDark ? Colors.white70 : const Color(0xFF334155)),
                ),
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            ref.read(notesProvider.notifier).snoozeAlarm(note.id, minutes: 5);
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Alarm snoozed for 5 minutes.'),
                backgroundColor: Color(0xFF6366F1),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          icon: const Icon(LucideIcons.alarmClockOff, size: 14),
          label: const Text('Snooze (5m)'),
        ),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            NoteEditorDialog.show(context, note: note);
          },
          child: const Text('Open Note'),
        ),
        ElevatedButton(
          onPressed: () {
            ref.read(notesProvider.notifier).dismissAlarm(note.id);
            Navigator.of(context).pop();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          child: const Text('Dismiss'),
        ),
      ],
    );
  }
}
