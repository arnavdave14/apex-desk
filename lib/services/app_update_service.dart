import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../utils/app_router.dart';
import 'api_config.dart';

/// Keep in sync with pubspec.yaml `version: 1.0.2+3`
const String kCurrentAppVersion = '1.0.2';
const int kCurrentAppBuildNumber = 3;

class AppUpdateInfo {
  final String version;
  final int buildNumber;
  final String releaseNotes;
  final bool mandatory;
  final String filename;
  final int fileSize;
  final String downloadUrl;

  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.releaseNotes,
    required this.mandatory,
    required this.filename,
    required this.fileSize,
    required this.downloadUrl,
  });

  String get formattedSize {
    if (fileSize <= 0) return '';
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  bool _checkedThisSession = false;

  bool _isNewerVersion(String serverVersion, int serverBuild) {
    if (serverBuild > kCurrentAppBuildNumber) return true;
    final sParts = serverVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final cParts = kCurrentAppVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final len = sParts.length > cParts.length ? sParts.length : cParts.length;
    for (int i = 0; i < len; i++) {
      final s = i < sParts.length ? sParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (s > c) return true;
      if (s < c) return false;
    }
    return false;
  }

  Future<void> checkForUpdate(WidgetRef ref) async {
    if (_checkedThisSession) return;
    if (kIsWeb || !Platform.isWindows) return;
    _checkedThisSession = true;

    await Future.delayed(const Duration(seconds: 2));

    try {
      final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final resp = await http
          .get(Uri.parse('$base/api/app/latest-version'))
          .timeout(const Duration(seconds: 5));

      if (resp.statusCode != 200) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      if (data['available'] != true) return;

      final serverVersion = (data['version'] ?? '1.0.0').toString();
      final serverBuild = (data['build_number'] as num?)?.toInt() ?? 0;

      if (!_isNewerVersion(serverVersion, serverBuild)) return;

      final rawPath = (data['download_url'] ?? '/api/app/download-update').toString();
      final fullDownloadUrl = rawPath.startsWith('http') ? rawPath : '$base$rawPath';

      final info = AppUpdateInfo(
        version: serverVersion,
        buildNumber: serverBuild,
        releaseNotes: (data['release_notes'] ?? '').toString(),
        mandatory: data['mandatory'] == true,
        filename: (data['filename'] ?? 'finalapexdesk.exe').toString(),
        fileSize: (data['file_size'] as num?)?.toInt() ?? 0,
        downloadUrl: fullDownloadUrl,
      );

      final navContext = ref.read(appRouterProvider).routerDelegate.navigatorKey.currentContext;
      if (navContext == null || !navContext.mounted) return;

      await showDialog<void>(
        context: navContext,
        barrierDismissible: !info.mandatory,
        builder: (ctx) => _AppUpdateDialog(info: info),
      );
    } catch (e) {
      debugPrint('AppUpdateService.checkForUpdate skipped: $e');
    }
  }
}

class _AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;
  const _AppUpdateDialog({required this.info});

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  bool _isDownloading = false;
  double _progress = 0.0;
  String? _error;

  Future<void> _downloadAndInstall() async {
    setState(() {
      _isDownloading = true;
      _progress = 0.0;
      _error = null;
    });

    try {
      final client = http.Client();
      final request = http.Request('GET', Uri.parse(widget.info.downloadUrl));
      final response = await client.send(request);

      if (response.statusCode != 200) {
        throw Exception('Server returned HTTP ${response.statusCode}');
      }

      final totalBytes = response.contentLength ?? widget.info.fileSize;
      final tempDir = await getTemporaryDirectory();
      final installerPath = p.join(tempDir.path, 'apexdesk_update_${widget.info.version}.exe');
      final file = File(installerPath);
      final sink = file.openWrite();

      int received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0 && mounted) {
          setState(() {
            _progress = (received / totalBytes).clamp(0.0, 1.0);
          });
        }
      }
      await sink.flush();
      await sink.close();
      client.close();

      await Process.start(
        installerPath,
        ['/SILENT', '/CLOSEAPPLICATIONS', '/RESTARTAPPLICATIONS'],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _error = 'Update failed: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Row(
        children: [
          const Icon(Icons.system_update_alt_rounded, color: Color(0xFF4F46E5)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Update Available (v${info.version})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'A new version of ApexDesk is ready to install${info.formattedSize.isNotEmpty ? ' (${info.formattedSize})' : ''}.',
              style: const TextStyle(fontSize: 13.5),
            ),
            if (info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  info.releaseNotes,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ],
            if (_isDownloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress > 0 ? _progress : null),
              const SizedBox(height: 6),
              Text(
                _progress > 0
                    ? 'Downloading update... ${(_progress * 100).toStringAsFixed(0)}%'
                    : 'Downloading update...',
                style: const TextStyle(fontSize: 12),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!info.mandatory && !_isDownloading)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
        FilledButton(
          onPressed: _isDownloading ? null : _downloadAndInstall,
          child: Text(_isDownloading ? 'Downloading...' : 'Update Now'),
        ),
      ],
    );
  }
}
