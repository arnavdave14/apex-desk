import 'dart:io';

void processDirectory(Directory dir) {
  final dynamicColors = [
    '_kTextSecondary', '_kTextPrimary', '_kTextMuted', 
    'kTextMuted', 'kTextPrim', 'kAccent', '_kAccent', 
    '_kSuccess', '_kWarning', '_kDanger', '_kOvertime',
    '_kCard', '_kBg', 'kBg', 'kCard', 'kTextPrimary', 'kTextSecondary'
  ];

  for (final entity in dir.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      var content = entity.readAsStringSync();
      var original = content;
      
      for (var prefix in ['TextStyle', 'Icon', 'BorderSide', 'Border', 'Text', 'LinearProgressIndicator']) {
        for (var color in dynamicColors) {
          final regExp = RegExp(r'const\s+' + prefix + r'\s*\(([^)]*?)\b' + color + r'\b', multiLine: true, dotAll: true);
          content = content.replaceAllMapped(regExp, (match) {
            return '$prefix(${match.group(1)!}$color';
          });
        }
      }

      if (content != original) {
        entity.writeAsStringSync(content);
        stdout.writeln('Updated ${entity.path}');
      }
    }
  }
}

void main() {
  processDirectory(Directory('lib'));
}
