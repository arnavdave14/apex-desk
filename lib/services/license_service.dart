import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pointycastle/asn1.dart';
import 'package:pointycastle/export.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'machine_id_service.dart';
import 'public_key.dart';

enum LicenseStatusState {
  unlicensed,
  active,
  expired,
  wrongMachine,
  invalidSignature,
  clockTampered,
  corrupted,
}

class LicensePayload {
  final String licenseId;
  final String productId;
  final String clientName;
  final String machineId;
  final String licenseType;
  final DateTime issuedAt;
  final DateTime validFrom;
  final DateTime validUntil;
  final String status;
  final String version;
  final String? notes;

  LicensePayload({
    required this.licenseId,
    required this.productId,
    required this.clientName,
    required this.machineId,
    required this.licenseType,
    required this.issuedAt,
    required this.validFrom,
    required this.validUntil,
    required this.status,
    required this.version,
    this.notes,
  });

  factory LicensePayload.fromJson(Map<String, dynamic> json) {
    return LicensePayload(
      licenseId: json['license_id'] ?? '',
      productId: json['product_id'] ?? '',
      clientName: json['client_name'] ?? '',
      machineId: json['machine_id'] ?? '',
      licenseType: json['license_type'] ?? '',
      issuedAt: DateTime.tryParse(json['issued_at'] ?? '') ?? DateTime.now(),
      validFrom: DateTime.tryParse(json['valid_from'] ?? '') ?? DateTime.now(),
      validUntil: DateTime.tryParse(json['valid_until'] ?? '') ?? DateTime.now(),
      status: json['status'] ?? 'ACTIVE',
      version: json['version'] ?? '1.0',
      notes: json['notes'],
    );
  }

  Map<String, dynamic> toJson() => {
        'license_id': licenseId,
        'product_id': productId,
        'client_name': clientName,
        'machine_id': machineId,
        'license_type': licenseType,
        'issued_at': issuedAt.toUtc().toIso8601String(),
        'valid_from': validFrom.toUtc().toIso8601String(),
        'valid_until': validUntil.toUtc().toIso8601String(),
        'status': status,
        'version': version,
        if (notes != null) 'notes': notes,
      };

  bool get isLifetime => validUntil.year >= 9000;
}

class LicenseValidationResult {
  final bool isValid;
  final LicenseStatusState state;
  final String errorMessage;
  final LicensePayload? payload;
  final int daysRemaining;

  LicenseValidationResult({
    required this.isValid,
    required this.state,
    required this.errorMessage,
    this.payload,
    this.daysRemaining = 0,
  });
}

class LicenseService {
  static final LicenseService instance = LicenseService._internal();
  LicenseService._internal();

  static const String _productId = "APEXDESK_DOCUMENTS";
  static const String _keyLastTime = "license_last_known_good_time";

  RSAPublicKey? _cachedPublicKey;

  /// Sorts keys deterministically for canonical JSON signature verification
  static String canonicalizeJsonMap(Map<String, dynamic> map) {
    final sortedKeys = map.keys.toList()..sort();
    final sortedMap = <String, dynamic>{};
    for (var k in sortedKeys) {
      sortedMap[k] = map[k];
    }
    return json.encode(sortedMap);
  }

  /// Parses PEM string into RSA Public Key safely
  RSAPublicKey get _publicKey {
    if (_cachedPublicKey != null) return _cachedPublicKey!;

    final cleanPem = kLicensePublicKeyPem
        .split('\n')
        .where((line) => !line.startsWith('-----'))
        .join('')
        .trim();
    final keyBytes = base64.decode(cleanPem);

    final asn1Parser = ASN1Parser(keyBytes);
    final topLevelSeq = asn1Parser.nextObject() as ASN1Sequence;
    final publicKeyBitString = topLevelSeq.elements![1] as ASN1BitString;

    final bytes = publicKeyBitString.stringValues;
    final publicKeyAsn1 = ASN1Parser(Uint8List.fromList(bytes!));
    final pkSeq = publicKeyAsn1.nextObject() as ASN1Sequence;

    final modulus = pkSeq.elements![0] as ASN1Integer;
    final exponent = pkSeq.elements![1] as ASN1Integer;

    _cachedPublicKey = RSAPublicKey(modulus.integer!, exponent.integer!);
    return _cachedPublicKey!;
  }

  /// Verifies RSA-2048 PKCS1v15 SHA-256 signature
  bool _verifySignature(String canonicalJson, Uint8List signatureBytes) {
    try {
      final signer = RSASigner(SHA256Digest(), '0609608648016503040201');
      signer.init(false, PublicKeyParameter<RSAPublicKey>(_publicKey));

      final dataBytes = utf8.encode(canonicalJson);
      final sig = RSASignature(signatureBytes);

      return signer.verifySignature(dataBytes, sig);
    } catch (e) {
      debugPrint("Signature verification exception: $e");
      return false;
    }
  }

  /// Retrieves the active license file path in %USERPROFILE%\Documents\ApexDesk Documents\license.lic
  Future<File> getLicenseFile() async {
    final docsDir = Directory(p.join(
      Platform.environment['USERPROFILE'] ?? Directory.current.path,
      'Documents',
      'ApexDesk Documents',
    ));
    if (!docsDir.existsSync()) {
      docsDir.createSync(recursive: true);
    }
    return File(p.join(docsDir.path, 'license.lic'));
  }

  /// Validates a raw license text string or file content
  Future<LicenseValidationResult> validateLicenseString(String rawKeyText) async {
    final trimmed = rawKeyText.trim();
    if (trimmed.isEmpty) {
      return LicenseValidationResult(
        isValid: false,
        state: LicenseStatusState.unlicensed,
        errorMessage: "No license key provided.",
      );
    }

    try {
      String payloadB64 = "";
      String sigB64 = "";

      if (trimmed.startsWith("APEXDESK-1.0:")) {
        final content = trimmed.substring("APEXDESK-1.0:".length);
        final parts = content.split('.');
        if (parts.length != 2) {
          return LicenseValidationResult(
            isValid: false,
            state: LicenseStatusState.corrupted,
            errorMessage: "Invalid license format.",
          );
        }
        payloadB64 = parts[0];
        sigB64 = parts[1];
      } else {
        // Try parsing JSON block
        final Map<String, dynamic> jsonMap = json.decode(trimmed);
        if (jsonMap.containsKey("payload") && jsonMap.containsKey("signature")) {
          final payloadData = jsonMap["payload"];
          payloadB64 = base64.encode(utf8.encode(json.encode(payloadData)));
          sigB64 = jsonMap["signature"];
        } else {
          return LicenseValidationResult(
            isValid: false,
            state: LicenseStatusState.corrupted,
            errorMessage: "Invalid license format structure.",
          );
        }
      }

      final payloadBytes = base64.decode(payloadB64);
      final sigBytes = base64.decode(sigB64);
      final payloadJsonStr = utf8.decode(payloadBytes);
      final Map<String, dynamic> payloadMap = json.decode(payloadJsonStr);

      // Deterministic canonical JSON sorting to match Python json.dumps(..., sort_keys=True, separators=(',', ':'))
      final canonicalJson = canonicalizeJsonMap(payloadMap);
      final isSigValid = _verifySignature(canonicalJson, sigBytes);

      if (!isSigValid) {
        return LicenseValidationResult(
          isValid: false,
          state: LicenseStatusState.invalidSignature,
          errorMessage: "License signature is invalid or has been modified.",
        );
      }

      final payload = LicensePayload.fromJson(payloadMap);

      // 1. Validate Product ID
      if (payload.productId != _productId) {
        return LicenseValidationResult(
          isValid: false,
          state: LicenseStatusState.corrupted,
          errorMessage: "License is not valid for Document Section.",
        );
      }

      // 2. Validate Machine ID
      final currentMachineId = await MachineIdService.instance.getMachineId();
      if (payload.machineId.toUpperCase() != currentMachineId.toUpperCase()) {
        return LicenseValidationResult(
          isValid: false,
          state: LicenseStatusState.wrongMachine,
          errorMessage: "License is not valid for this machine.",
          payload: payload,
        );
      }

      // 3. Validate Date Range
      final now = DateTime.now();

      if (now.isBefore(payload.validFrom)) {
        return LicenseValidationResult(
          isValid: false,
          state: LicenseStatusState.expired,
          errorMessage: "License is not valid yet.",
          payload: payload,
        );
      }

      if (!payload.isLifetime && now.isAfter(payload.validUntil)) {
        return LicenseValidationResult(
          isValid: false,
          state: LicenseStatusState.expired,
          errorMessage: "License has expired.",
          payload: payload,
        );
      }

      // 4. Clock-Tampering Check
      final prefs = await SharedPreferences.getInstance();
      final lastTimeMs = prefs.getInt(_keyLastTime) ?? 0;
      if (lastTimeMs > 0) {
        final lastTime = DateTime.fromMillisecondsSinceEpoch(lastTimeMs);
        // If current time is more than 2 hours behind last recorded time, flag clock rollback
        if (now.isBefore(lastTime.subtract(const Duration(hours: 2)))) {
          return LicenseValidationResult(
            isValid: false,
            state: LicenseStatusState.clockTampered,
            errorMessage: "System clock rollback detected. Please correct system time.",
            payload: payload,
          );
        }
      }

      // Update last known good timestamp
      await prefs.setInt(_keyLastTime, now.millisecondsSinceEpoch);

      // Calculate days remaining (normalized to pure calendar days so hours/minutes don't reduce day count prematurely)
      int daysRemaining;
      if (payload.isLifetime) {
        daysRemaining = 99999;
      } else {
        final targetDay = DateTime.utc(payload.validUntil.year, payload.validUntil.month, payload.validUntil.day);
        final currentDay = DateTime.utc(now.year, now.month, now.day);
        daysRemaining = targetDay.difference(currentDay).inDays;
        if (daysRemaining < 0) daysRemaining = 0;
      }

      return LicenseValidationResult(
        isValid: true,
        state: LicenseStatusState.active,
        errorMessage: "Active License",
        payload: payload,
        daysRemaining: daysRemaining,
      );
    } catch (e) {
      debugPrint("License validation exception: $e");
      return LicenseValidationResult(
        isValid: false,
        state: LicenseStatusState.corrupted,
        errorMessage: "Invalid license format.",
      );
    }
  }

  /// Validates the currently saved local license file
  Future<LicenseValidationResult> checkCurrentLicense() async {
    final file = await getLicenseFile();
    if (!file.existsSync()) {
      return LicenseValidationResult(
        isValid: false,
        state: LicenseStatusState.unlicensed,
        errorMessage: "No license file found.",
      );
    }

    try {
      final rawText = file.readAsStringSync();
      return await validateLicenseString(rawText);
    } catch (e) {
      return LicenseValidationResult(
        isValid: false,
        state: LicenseStatusState.corrupted,
        errorMessage: "Failed to read license file.",
      );
    }
  }

  /// Activates a raw license text key string by saving it locally
  Future<LicenseValidationResult> activateLicenseKey(String rawKeyText) async {
    final result = await validateLicenseString(rawKeyText);
    if (result.isValid) {
      final file = await getLicenseFile();
      await file.writeAsString(rawKeyText.trim());
    }
    return result;
  }

  /// Safely deactivates the current license by deleting the license file.
  /// Returns LicenseValidationResult with isValid: false and state: unlicensed on success.
  /// If deactivation fails, throws an Exception so callers can preserve current state safely.
  Future<LicenseValidationResult> deactivateLicense() async {
    final file = await getLicenseFile();
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (e) {
        debugPrint("License deactivation file deletion exception: $e");
        throw Exception("Failed to remove license file: $e");
      }
    }
    return LicenseValidationResult(
      isValid: false,
      state: LicenseStatusState.unlicensed,
      errorMessage: "No license file found.",
    );
  }
}
