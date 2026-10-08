import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/attendance_model.dart';

enum PresenceStatus {
  inOffice,
  remoteWfh,
  notConfigured,
  checking,
}

class PresenceResult {
  final PresenceStatus status;
  final bool isOffice;
  final String? detectedSsid;
  final String? detectedBssid;
  final String? detectedIp;
  final String message;

  const PresenceResult({
    required this.status,
    required this.isOffice,
    this.detectedSsid,
    this.detectedBssid,
    this.detectedIp,
    required this.message,
  });
}

class NetworkPresenceService {
  static final NetworkPresenceService _instance = NetworkPresenceService._internal();
  factory NetworkPresenceService() => _instance;
  NetworkPresenceService._internal();

  /// Captures current network info (SSID, BSSID, IP) from the local system.
  Future<Map<String, String?>> captureCurrentNetwork() async {
    String? ssid;
    String? bssid;
    String? localIp;

    try {
      // 1. Get Local IPv4 Address
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );

      for (final interface in interfaces) {
        for (final addr in interface.addresses) {
          if (!addr.isLoopback && addr.address.isNotEmpty) {
            localIp = addr.address;
            break;
          }
        }
        if (localIp != null) break;
      }

      // 2. On Windows: Query WLAN interface for SSID & BSSID
      if (Platform.isWindows) {
        final result = await Process.run('netsh', ['wlan', 'show', 'interfaces']);
        if (result.exitCode == 0) {
          final output = result.stdout.toString();
          for (final line in output.split('\n')) {
            final trimmed = line.trim();
            if (RegExp(r'^\s*SSID\s*:', caseSensitive: false).hasMatch(trimmed) &&
                !RegExp(r'BSSID', caseSensitive: false).hasMatch(trimmed)) {
              final parts = trimmed.split(':');
              if (parts.length >= 2) {
                final val = parts.sublist(1).join(':').trim();
                if (val.isNotEmpty) ssid = val;
              }
            } else if (RegExp(r'BSSID\s*:', caseSensitive: false).hasMatch(trimmed)) {
              final parts = trimmed.split(':');
              if (parts.length >= 2) {
                final val = parts.sublist(1).join(':').trim();
                if (val.isNotEmpty) bssid = val;
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[NetworkPresenceService] Error capturing network: $e');
    }

    return {
      'ssid': ssid,
      'bssid': bssid,
      'ip': localIp,
    };
  }

  bool _checkIpMatch(String currentIp, String configuredIpRange) {
    final allowedRanges = configuredIpRange
        .split(',')
        .map((r) => r.trim())
        .where((r) => r.isNotEmpty)
        .toList();

    for (final range in allowedRanges) {
      if (range.endsWith('.*')) {
        final prefix = range.substring(0, range.length - 2);
        if (currentIp.startsWith(prefix)) {
          return true;
        }
      } else if (range == currentIp) {
        return true;
      }
    }
    return false;
  }

  /// Checks whether the user's current network matches the configured office network.
  Future<PresenceResult> evaluatePresence(OfficeSettingsDataModel? settings) async {
    final configuredSsid = settings?.officeWifiSsid?.trim();
    final configuredBssid = settings?.officeWifiBssid?.trim();
    final configuredIpRange = settings?.officeIpRange?.trim();

    final hasSsidConfig = configuredSsid != null && configuredSsid.isNotEmpty;
    final hasBssidConfig = configuredBssid != null && configuredBssid.isNotEmpty;
    final hasIpConfig = configuredIpRange != null && configuredIpRange.isNotEmpty;
    final hasRestrictions = hasSsidConfig || hasBssidConfig || hasIpConfig;

    final currentNet = await captureCurrentNetwork();
    final currentSsid = currentNet['ssid'];
    final currentBssid = currentNet['bssid'];
    final currentIp = currentNet['ip'];

    if (!hasRestrictions) {
      return PresenceResult(
        status: PresenceStatus.notConfigured,
        isOffice: true,
        detectedSsid: currentSsid,
        detectedBssid: currentBssid,
        detectedIp: currentIp,
        message: 'Office network restrictions not configured. Defaulting to In-Office.',
      );
    }

    bool matched = false;
    String matchReason = '';

    final isOnWifi = currentSsid != null && currentSsid.isNotEmpty;

    if (isOnWifi) {
      // User is connected to a Wi-Fi network.

      // 1. Hardware BSSID match (router MAC address, spoof-proof)
      if (hasBssidConfig && currentBssid != null && currentBssid.isNotEmpty) {
        if (currentBssid.toLowerCase() == configuredBssid.toLowerCase()) {
          matched = true;
          matchReason = 'Verified via Office Router Hardware (BSSID)';
        }
      }

      // 2. Wi-Fi SSID match (if office Wi-Fi name is configured)
      if (!matched && hasSsidConfig) {
        final allowedSsids = configuredSsid
            .split(',')
            .map((s) => s.trim().toLowerCase())
            .where((s) => s.isNotEmpty)
            .toList();

        if (allowedSsids.contains(currentSsid.toLowerCase())) {
          matched = true;
          matchReason = 'Connected to Office Wi-Fi ($currentSsid)';
        } else {
          // Connected to a Wi-Fi that does NOT match office Wi-Fi (e.g. mobile hotspot "Bhavik ⚡")
          // Subnet IP must NOT override foreign Wi-Fi.
          return PresenceResult(
            status: PresenceStatus.remoteWfh,
            isOffice: false,
            detectedSsid: currentSsid,
            detectedBssid: currentBssid,
            detectedIp: currentIp,
            message: 'Connected to $currentSsid (Remote Wi-Fi)',
          );
        }
      }

      // 3. If only IP range was configured (no Wi-Fi SSID specified)
      if (!matched && !hasSsidConfig && hasIpConfig && currentIp != null) {
        if (_checkIpMatch(currentIp, configuredIpRange)) {
          matched = true;
          matchReason = 'Connected to Office IP Subnet ($currentIp)';
        }
      }
    } else {
      // User is on Ethernet / LAN Cable (no Wi-Fi SSID)
      if (hasIpConfig && currentIp != null) {
        if (_checkIpMatch(currentIp, configuredIpRange)) {
          matched = true;
          matchReason = 'Connected via Office LAN Cable ($currentIp)';
        }
      }
    }

    if (matched) {
      return PresenceResult(
        status: PresenceStatus.inOffice,
        isOffice: true,
        detectedSsid: currentSsid,
        detectedBssid: currentBssid,
        detectedIp: currentIp,
        message: matchReason,
      );
    } else {
      return PresenceResult(
        status: PresenceStatus.remoteWfh,
        isOffice: false,
        detectedSsid: currentSsid,
        detectedBssid: currentBssid,
        detectedIp: currentIp,
        message: currentSsid != null
            ? 'Connected to $currentSsid (Remote Network)'
            : 'Remote Network detected (WFH Mode)',
      );
    }
  }
}
