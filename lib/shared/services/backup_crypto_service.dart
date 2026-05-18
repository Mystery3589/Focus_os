import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Best-effort encryption wrapper for cloud/local backups.
///
/// Design goals:
/// - Backwards compatible: plaintext JSON remains readable.
/// - Cross-device: user supplies a passphrase; different devices can decrypt.
/// - Safe format detection: encrypted payloads start with a fixed prefix.
///
/// Format:
///   FOCUS_ENC_V1|b64(salt)|b64(nonce)|b64(ciphertext)
///
/// where ciphertext is AES-GCM output produced by `cryptography`.
class BackupCryptoService {
  BackupCryptoService._();

  static final BackupCryptoService instance = BackupCryptoService._();

  static const String prefEncryptEnabled = 'backupEncryptEnabled';

  static const String _prefix = 'FOCUS_ENC_V1|';

  // Store passphrase in secure storage (per-device). Users must use the same
  // passphrase on each device to decrypt cross-device backups.
  static const String _secureKeyPassphrase = 'backupEncryptionPassphrase';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  bool looksEncrypted(String s) => s.startsWith(_prefix);

  Future<bool> isEncryptionEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(prefEncryptEnabled) ?? false;
  }

  Future<void> setEncryptionEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefEncryptEnabled, enabled);
  }

  Future<bool> hasPassphrase() async {
    if (kIsWeb) return false; // we disable passphrase storage on web for now
    final v = await _secure.read(key: _secureKeyPassphrase);
    return v != null && v.trim().isNotEmpty;
  }

  Future<void> setPassphrase(String passphrase) async {
    if (kIsWeb) return;
    await _secure.write(key: _secureKeyPassphrase, value: passphrase);
  }

  Future<void> clearPassphrase() async {
    if (kIsWeb) return;
    await _secure.delete(key: _secureKeyPassphrase);
  }

  Future<String?> _readPassphrase() async {
    if (kIsWeb) return null;
    final v = await _secure.read(key: _secureKeyPassphrase);
    if (v == null) return null;
    final trimmed = v.trim();
    if (trimmed.isEmpty) return null;
    return trimmed;
  }

  Future<SecretKey> _deriveKey({required String passphrase, required List<int> salt}) async {
    // PBKDF2(HMAC-SHA256) → 32 bytes key.
    // 100k iterations is a reasonable baseline for local encryption.
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 100000,
      bits: 256,
    );

    final secretKey = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );

    return secretKey;
  }

  List<int> _randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }

  /// Validates that a passphrase can encrypt + decrypt a sample payload.
  ///
  /// This does not persist the passphrase (safe to call from UI before saving).
  Future<bool> testPassphraseRoundtrip(String passphrase) async {
    final p = passphrase.trim();
    if (p.isEmpty) return false;

    try {
      const sample = 'disciplo_backup_crypto_roundtrip_v1';
      final salt = _randomBytes(16);
      final nonce = _randomBytes(12);

      final key = await _deriveKey(passphrase: p, salt: salt);
      final algo = AesGcm.with256bits();

      final box = await algo.encrypt(
        utf8.encode(sample),
        secretKey: key,
        nonce: nonce,
      );

      final clear = await algo.decrypt(box, secretKey: key);
      return utf8.decode(clear) == sample;
    } catch (_) {
      return false;
    }
  }

  /// Encrypts plaintext if encryption is enabled.
  ///
  /// If encryption is enabled but passphrase is missing, returns plaintext.
  /// Callers should handle this as an error if they require encryption.
  Future<String> maybeEncryptForStorage(String plaintext) async {
    final enabled = await isEncryptionEnabled();
    if (!enabled) return plaintext;

    final passphrase = await _readPassphrase();
    if (passphrase == null) return plaintext;

    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);

    final key = await _deriveKey(passphrase: passphrase, salt: salt);
    final algo = AesGcm.with256bits();

    final box = await algo.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: nonce,
    );

    final b64Salt = base64Encode(salt);
    final b64Nonce = base64Encode(nonce);
    final b64Cipher = base64Encode(box.concatenation());

    return '$_prefix$b64Salt|$b64Nonce|$b64Cipher';
  }

  /// Decrypts payload if it looks encrypted, otherwise returns original.
  ///
  /// Returns null if the payload is encrypted but cannot be decrypted (missing
  /// passphrase or wrong passphrase/corrupt payload).
  Future<String?> maybeDecryptFromStorage(String payload) async {
    if (!looksEncrypted(payload)) return payload;

    final passphrase = await _readPassphrase();
    if (passphrase == null) return null;

    try {
      final parts = payload.split('|');
      // Expected: [FOCUS_ENC_V1, b64salt, b64nonce, b64cipher]
      if (parts.length != 4) return null;
      if (!payload.startsWith(_prefix)) return null;

      final salt = base64Decode(parts[1]);
      final cipherBytes = base64Decode(parts[3]);

      final key = await _deriveKey(passphrase: passphrase, salt: salt);
      final algo = AesGcm.with256bits();
      final box = SecretBox.fromConcatenation(cipherBytes, nonceLength: 12, macLength: 16);

      // Nonce is embedded in the concatenation produced by `SecretBox.concatenation()`.
      // We keep the explicit nonce field in the serialized format for readability.
      // (If mismatched, decryption will fail anyway.)
      final clear = await algo.decrypt(box, secretKey: key);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }
}
