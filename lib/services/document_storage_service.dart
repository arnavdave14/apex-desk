import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart' as path_provider;

enum DocumentFolderType {
  base,
  reports,
  printouts,
  downloads,
}

class DocumentStorageService {
  static final DocumentStorageService instance = DocumentStorageService._internal();

  DocumentStorageService._internal();

  Directory? _baseDir;
  Directory? _reportsDir;
  Directory? _printoutsDir;
  Directory? _downloadsDir;

  Future<void> ensureDirectoriesExist() async {
    try {
      final docDir = await path_provider.getApplicationDocumentsDirectory();
      _baseDir = Directory(p.join(docDir.path, 'ApexDesk Documents'));
      _reportsDir = Directory(p.join(_baseDir!.path, 'Reports'));
      _printoutsDir = Directory(p.join(_baseDir!.path, 'Printouts'));
      _downloadsDir = Directory(p.join(_baseDir!.path, 'Downloads'));

      if (!await _baseDir!.exists()) {
        await _baseDir!.create(recursive: true);
      }
      if (!await _reportsDir!.exists()) {
        await _reportsDir!.create(recursive: true);
      }
      if (!await _printoutsDir!.exists()) {
        await _printoutsDir!.create(recursive: true);
      }
      if (!await _downloadsDir!.exists()) {
        await _downloadsDir!.create(recursive: true);
      }

      debugPrint('ApexDesk Document Storage initialized at: ${_baseDir!.path}');
    } catch (e) {
      debugPrint('Error initializing document storage directories: $e');
    }
  }

  Future<Directory> getBaseDirectory() async {
    if (_baseDir == null || !await _baseDir!.exists()) {
      await ensureDirectoriesExist();
    }
    return _baseDir!;
  }

  Future<Directory> getReportsDirectory() async {
    if (_reportsDir == null || !await _reportsDir!.exists()) {
      await ensureDirectoriesExist();
    }
    return _reportsDir!;
  }

  Future<Directory> getPrintoutsDirectory() async {
    if (_printoutsDir == null || !await _printoutsDir!.exists()) {
      await ensureDirectoriesExist();
    }
    return _printoutsDir!;
  }

  Future<Directory> getDownloadsDirectory() async {
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      final dir = await path_provider.getDownloadsDirectory();
      if (dir != null) return dir;
    }
    // Fallback
    if (_downloadsDir == null || !await _downloadsDir!.exists()) {
      await ensureDirectoriesExist();
    }
    return _downloadsDir!;
  }

  Future<File> saveReportFile(String fileName, Uint8List bytes) async {
    final dir = await getReportsDirectory();
    final file = File(p.join(dir.path, fileName));
    return await file.writeAsBytes(bytes);
  }

  Future<File> savePrintoutFile(String fileName, Uint8List bytes) async {
    final dir = await getPrintoutsDirectory();
    final file = File(p.join(dir.path, fileName));
    return await file.writeAsBytes(bytes);
  }

  Future<File> saveDownloadFile(String fileName, Uint8List bytes) async {
    final dir = await getDownloadsDirectory();
    final file = File(p.join(dir.path, fileName));
    return await file.writeAsBytes(bytes);
  }

  // ── Generate Report destination ────────────────────────────────────────────
  // Resolves  Downloads/ApexDesk Reports/  on Windows (and analogous on other
  // platforms). Auto-creates the folder if it does not exist.
  Future<Directory> getApexDeskReportsDirectory() async {
    final downloadsBase = await getDownloadsDirectory();
    final dir = Directory(p.join(downloadsBase.path, 'ApexDesk Reports'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Saves [bytes] as [fileName] inside  Downloads/ApexDesk Reports/.
  /// Appends suffix (1), (2) if duplicate file exists. Returns the full path of the saved file.
  Future<String> saveApexDeskReport(String fileName, List<int> bytes) async {
    final dir = await getApexDeskReportsDirectory();
    // Sanitize filename (remove Windows-invalid characters)
    final safe = fileName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
    final baseName = p.basenameWithoutExtension(safe);
    var ext = p.extension(safe);
    if (ext.isEmpty) ext = '.pdf';

    var finalPath = p.join(dir.path, '$baseName$ext');
    int suffix = 1;
    while (await File(finalPath).exists()) {
      finalPath = p.join(dir.path, '$baseName ($suffix)$ext');
      suffix++;
    }

    final file = File(finalPath);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  Future<void> openFileInExplorer(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', filePath]);
      } else if (Platform.isMacOS) {
        await Process.run('open', ['-R', filePath]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [p.dirname(filePath)]);
      }
    } catch (e) {
      debugPrint('Error selecting file in file explorer: $e');
    }
  }

  Future<void> openFolderInExplorer([DocumentFolderType type = DocumentFolderType.base]) async {
    try {
      Directory targetDir;
      switch (type) {
        case DocumentFolderType.reports:
          targetDir = await getReportsDirectory();
          break;
        case DocumentFolderType.printouts:
          targetDir = await getPrintoutsDirectory();
          break;
        case DocumentFolderType.downloads:
          targetDir = await getDownloadsDirectory();
          break;
        case DocumentFolderType.base:
          targetDir = await getBaseDirectory();
          break;
      }

      if (Platform.isWindows) {
        await Process.run('explorer.exe', [targetDir.path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [targetDir.path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [targetDir.path]);
      }
    } catch (e) {
      debugPrint('Error opening directory in file explorer: $e');
    }
  }
}
