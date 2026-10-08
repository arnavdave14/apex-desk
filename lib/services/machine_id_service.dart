import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class MachineIdService {
  static final MachineIdService instance = MachineIdService._internal();
  MachineIdService._internal();

  String? _cachedMachineId;

  /// Returns the deterministic, human-readable Machine ID for this Windows PC.
  /// Format: JS-XXXX-XXXX-XXXX-XXXX
  Future<String> getMachineId() async {
    if (_cachedMachineId != null && _cachedMachineId!.isNotEmpty) {
      return _cachedMachineId!;
    }

    try {
      final rawComponents = await _collectHardwareIdentifiers();
      final normalized = _normalizeComponents(rawComponents);
      _cachedMachineId = _generateFormattedHash(normalized);
      return _cachedMachineId!;
    } catch (e) {
      debugPrint("MachineIdService error: $e");
      // Fallback deterministic fallback ID based on computer name if hardware query fails
      final fallbackRaw = "FALLBACK_${Platform.localHostname}_APEXDESK";
      _cachedMachineId = _generateFormattedHash([fallbackRaw]);
      return _cachedMachineId!;
    }
  }

  /// Collects Windows system/hardware identifiers via PowerShell / Registry queries
  Future<List<String>> _collectHardwareIdentifiers() async {
    final components = <String>[];

    if (Platform.isWindows) {
      // 1. Get Windows MachineGuid from Registry
      try {
        final regResult = await Process.run('reg', [
          'query',
          r'HKLM\SOFTWARE\Microsoft\Cryptography',
          '/v',
          'MachineGuid'
        ]);
        if (regResult.exitCode == 0) {
          final output = regResult.stdout.toString();
          final match = RegExp(r'MachineGuid\s+REG_SZ\s+([^\s]+)').firstMatch(output);
          if (match != null && match.group(1) != null) {
            components.add(match.group(1)!);
          }
        }
      } catch (_) {}

      // 2. Get Motherboard Serial & Processor ID via PowerShell
      try {
        final psResult = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          r'Get-CimInstance Win32_BaseBoard | Select-Object -ExpandProperty SerialNumber; Get-CimInstance Win32_Processor | Select-Object -ExpandProperty ProcessorId'
        ]);
        if (psResult.exitCode == 0) {
          final lines = psResult.stdout.toString().split('\n');
          for (var line in lines) {
            final trimmed = line.trim();
            if (trimmed.isNotEmpty && trimmed != 'To be filled by O.E.M.') {
              components.add(trimmed);
            }
          }
        }
      } catch (_) {}

      // 3. Get System OS / Disk Serial
      try {
        final psDisk = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          r'Get-CimInstance Win32_OperatingSystem | Select-Object -ExpandProperty SerialNumber'
        ]);
        if (psDisk.exitCode == 0) {
          final trimmed = psDisk.stdout.toString().trim();
          if (trimmed.isNotEmpty) {
            components.add(trimmed);
          }
        }
      } catch (_) {}
    }

    // Fallback if no component was gathered
    if (components.isEmpty) {
      components.add(Platform.localHostname);
    }

    return components;
  }

  /// Normalizes hardware component strings
  List<String> _normalizeComponents(List<String> raw) {
    return raw
        .map((s) => s.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), ''))
        .where((s) => s.isNotEmpty && s != 'TOBEFILLEDBYOEM' && s != 'NONE')
        .toList();
  }

  /// Computes SHA-256 hash and formats as JS-XXXX-XXXX-XXXX-XXXX
  String _generateFormattedHash(List<String> normalized) {
    final combined = normalized.join("::");
    final bytes = utf8.encode(combined);
    final digest = sha256.convert(bytes).toString().toUpperCase();

    // Pick 16 hex characters in 4 groups of 4: e.g. JS-A7F4-92BC-81DE-45X2
    final part1 = digest.substring(0, 4);
    final part2 = digest.substring(4, 8);
    final part3 = digest.substring(8, 12);
    final part4 = digest.substring(12, 16);

    return "JS-$part1-$part2-$part3-$part4";
  }

  /// Copies Machine ID to system clipboard
  Future<void> copyToClipboard(String machineId) async {
    await Clipboard.setData(ClipboardData(text: machineId));
  }
}
