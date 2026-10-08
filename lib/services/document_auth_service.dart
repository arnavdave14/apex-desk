import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DocumentAuthService {
  static final DocumentAuthService instance = DocumentAuthService._internal();
  DocumentAuthService._internal();

  static const String _keyUserId = 'doc_section_user_id';
  static const String _keyPasswordHash = 'doc_section_password_hash';
  static const String _keySessionToken = 'doc_section_session_token';
  static const String _keySessionUserId = 'doc_section_session_user_id';
  static const String _keySessionTimestamp = 'doc_section_session_timestamp';
  static const int _sessionValidityDays = 30;

  static const String defaultUserId = 'admin';
  static const String defaultPassword1 = 'admin';
  static const String defaultPassword2 = 'admin123';

  /// Hashes a plain-text password using SHA-256
  String hashPassword(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Verifies User ID and Password offline without network calls.
  Future<bool> verifyCredentials(String userId, String password) async {
    final trimmedUser = userId.trim();
    if (trimmedUser.isEmpty || password.isEmpty) {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final storedUser = prefs.getString(_keyUserId) ?? defaultUserId;
      final storedHash = prefs.getString(_keyPasswordHash);

      // User ID matching (case-insensitive)
      if (trimmedUser.toLowerCase() != storedUser.toLowerCase()) {
        return false;
      }

      final inputHash = hashPassword(password);

      if (storedHash == null || storedHash.isEmpty) {
        // Initial first-time setup: accept either 'admin' or 'admin123'
        final defaultHash1 = hashPassword(defaultPassword1);
        final defaultHash2 = hashPassword(defaultPassword2);
        if (inputHash == defaultHash1 || inputHash == defaultHash2) {
          // Store hash on first successful login to lock it down
          await prefs.setString(_keyUserId, defaultUserId);
          await prefs.setString(_keyPasswordHash, inputHash);
          return true;
        }
        return false;
      }

      // Secure hash comparison
      return inputHash == storedHash;
    } catch (e) {
      debugPrint("DocumentAuthService error: $e");
      return false;
    }
  }

  /// Updates the password hash locally.
  Future<bool> updatePassword(String newPassword) async {
    if (newPassword.isEmpty) {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final newHash = hashPassword(newPassword);
      await prefs.setString(_keyUserId, defaultUserId);
      await prefs.setString(_keyPasswordHash, newHash);
      return true;
    } catch (e) {
      debugPrint("DocumentAuthService updatePassword error: $e");
      return false;
    }
  }

  /// Saves a persistent authenticated session locally.
  /// Never stores plaintext passwords.
  Future<void> saveSession(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final sessionToken = hashPassword('$userId:$now:apexdesk_doc_secure_session');
      await prefs.setString(_keySessionToken, sessionToken);
      await prefs.setString(_keySessionUserId, userId.trim());
      await prefs.setInt(_keySessionTimestamp, now);
      debugPrint("DocumentAuthService: Persistent session saved successfully for user: $userId");
    } catch (e) {
      debugPrint("DocumentAuthService saveSession error: $e");
    }
  }

  /// Validates whether a persisted session exists, is not expired, and matches security criteria.
  Future<bool> hasValidSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_keySessionToken);
      final userId = prefs.getString(_keySessionUserId);
      final timestamp = prefs.getInt(_keySessionTimestamp);

      if (token == null || token.isEmpty || userId == null || userId.isEmpty || timestamp == null) {
        return false;
      }

      // Check session expiry
      final now = DateTime.now().millisecondsSinceEpoch;
      final maxAgeMs = _sessionValidityDays * 24 * 60 * 60 * 1000;
      if (now - timestamp > maxAgeMs || timestamp > now) {
        debugPrint("DocumentAuthService: Persisted session expired. Clearing.");
        await clearSession();
        return false;
      }

      // Verify user ID matches configured user ID
      final storedUser = prefs.getString(_keyUserId) ?? defaultUserId;
      if (userId.toLowerCase() != storedUser.toLowerCase()) {
        debugPrint("DocumentAuthService: Persisted session user mismatch. Clearing.");
        await clearSession();
        return false;
      }

      // Verify session token integrity
      final expectedToken = hashPassword('$userId:$timestamp:apexdesk_doc_secure_session');
      if (token != expectedToken) {
        debugPrint("DocumentAuthService: Persisted session token corrupted. Clearing.");
        await clearSession();
        return false;
      }

      return true;
    } catch (e) {
      debugPrint("DocumentAuthService hasValidSession error: $e");
      return false;
    }
  }

  /// Clears the persistent session (called on explicit Logout or invalid session).
  Future<void> clearSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keySessionToken);
      await prefs.remove(_keySessionUserId);
      await prefs.remove(_keySessionTimestamp);
      debugPrint("DocumentAuthService: Persistent session cleared.");
    } catch (e) {
      debugPrint("DocumentAuthService clearSession error: $e");
    }
  }
}
