// ignore_for_file: avoid_print
import 'dart:io';

void main() {
  final dir = Directory('lib');
  final files = dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

  int elevatedCount = 0;
  int textBtnCount = 0;
  int outlinedCount = 0;
  int iconBtnCount = 0;
  int textFieldCount = 0;

  for (final file in files) {
    final content = file.readAsStringSync();
    if (content.contains('ElevatedButton')) elevatedCount++;
    if (content.contains('TextButton')) textBtnCount++;
    if (content.contains('OutlinedButton')) outlinedCount++;
    if (content.contains('IconButton')) iconBtnCount++;
    if (content.contains('TextField') || content.contains('TextFormField')) textFieldCount++;
  }

  print('ElevatedButton files: $elevatedCount');
  print('TextButton files: $textBtnCount');
  print('OutlinedButton files: $outlinedCount');
  print('IconButton files: $iconBtnCount');
  print('TextField files: $textFieldCount');
}
