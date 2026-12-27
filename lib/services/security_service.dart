import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart' as legacy_crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LockCredentialType {
  pin4Legacy,
  pin6,
  passphrase,
}

class SecurityService {
  SecurityService._();
  static final SecurityService instance = SecurityService._();

  static const _legacyPinHashKey = 'jotlook_pin_sha256';
  static const _kdfRecordKey = 'jotlook_lock_kdf_v2';
  static const _failedCountKey = 'jotlook_lock_failed_count';
  static const _lockoutUntilMsKey = 'jotlook_lock_until_ms';
  static const int _kdfIterations = 100000;
  static const MethodChannel _channel =
      MethodChannel('com.phd.jotlook/security');

  final LocalAuthentication _localAuth = LocalAuthentication();

  /// Toggles platform privacy screen (`FLAG_SECURE` on Android, privacy blur
  /// overlay in App Switcher on iOS) when lock is active.
  Future<void> setSecureScreen(bool enabled) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>(
        'setSecureScreen',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  /// Escalating backoff schedule (Section 05.2): NEVER wipes user data.
  static int cooldownSecondsForAttempts(int failedAttempts) {
    if (failedAttempts < 5) return 0;
    if (failedAttempts < 8) return 15;
    if (failedAttempts < 10) return 30;
    if (failedAttempts < 12) return 60;
    return 300;
  }

  String _legacyHashPin(String pin) {
    final bytes = utf8.encode('jotlook_salt_v1:$pin');
    return legacy_crypto.sha256.convert(bytes).toString();
  }

  Future<List<int>> _deriveKdfBytes(
    String secret,
    List<int> salt, {
    int iterations = _kdfIterations,
  }) async {
    // Run PBKDF2-HMAC-SHA256 in a background isolate so 100k iterations NEVER
    // freeze the UI thread during PIN setup or unlock.
    return Isolate.run(() async {
      final kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      );
      final secretKey = await kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(secret)),
        nonce: salt,
      );
      return secretKey.extractBytes();
    });
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static List<int> _randomSalt(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  /// Stores a PIN (4-digit legacy, 6-digit default) or alphanumeric passphrase
  /// derived with PBKDF2-HMAC-SHA256 + 16-byte random CSPRNG salt.
  Future<void> setPin(
    String secret, {
    LockCredentialType? type,
    SharedPreferences? prefsOverride,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final resolvedType = type ??
        (RegExp(r'^\d{6}$').hasMatch(secret)
            ? LockCredentialType.pin6
            : (RegExp(r'^\d{4}$').hasMatch(secret)
                ? LockCredentialType.pin4Legacy
                : LockCredentialType.passphrase));
    final salt = _randomSalt(16);
    final hash = await _deriveKdfBytes(secret, salt);
    final record = jsonEncode({
      'v': 2,
      'type': resolvedType.name,
      'iter': _kdfIterations,
      'salt': base64Encode(salt),
      'hash': base64Encode(hash),
    });
    await prefs.setString(_kdfRecordKey, record);
    await prefs.remove(_legacyPinHashKey);
    await prefs.remove(_failedCountKey);
    await prefs.remove(_lockoutUntilMsKey);
  }

  Future<void> clearPin({SharedPreferences? prefsOverride}) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    await prefs.remove(_kdfRecordKey);
    await prefs.remove(_legacyPinHashKey);
    await prefs.remove(_failedCountKey);
    await prefs.remove(_lockoutUntilMsKey);
  }

  Future<bool> hasPin({SharedPreferences? prefsOverride}) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    return (prefs.getString(_kdfRecordKey) ?? '').isNotEmpty ||
        (prefs.getString(_legacyPinHashKey) ?? '').isNotEmpty;
  }

  /// Detects credential type so [PinLockScreen] adapts cleanly between
  /// legacy 4-digit PINs, new 6-digit PINs, and alphanumeric passphrases.
  Future<LockCredentialType> getCredentialType({
    SharedPreferences? prefsOverride,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(_kdfRecordKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final t = map['type'] as String?;
        for (final item in LockCredentialType.values) {
          if (item.name == t) return item;
        }
      } catch (_) {}
      return LockCredentialType.pin6;
    }
    if ((prefs.getString(_legacyPinHashKey) ?? '').isNotEmpty) {
      return LockCredentialType.pin4Legacy;
    }
    return LockCredentialType.pin6;
  }

  Future<int> getRemainingCooldownSeconds({
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final untilMs = prefs.getInt(_lockoutUntilMsKey) ?? 0;
    if (untilMs <= 0) return 0;
    final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final rem = ((untilMs - nowMs) / 1000.0).ceil();
    if (rem <= 0) return 0;
    // Cap remaining lockout against extreme backward clock skew (max 300s).
    return rem > 300 ? 300 : rem;
  }

  /// Verifies PIN/passphrase. Transparently upgrades legacy v1 4-digit SHA-256
  /// hashes to PBKDF2-HMAC-SHA256 upon valid entry without breaking user data!
  Future<bool> verifyPin(
    String secret, {
    SharedPreferences? prefsOverride,
    DateTime? now,
  }) async {
    final prefs = prefsOverride ?? await SharedPreferences.getInstance();
    final remaining = await getRemainingCooldownSeconds(
      prefsOverride: prefs,
      now: now,
    );
    if (remaining > 0) return false;

    final rawKdf = prefs.getString(_kdfRecordKey);
    var matched = false;

    if (rawKdf != null && rawKdf.isNotEmpty) {
      try {
        final map = jsonDecode(rawKdf) as Map<String, dynamic>;
        final iter = (map['iter'] as num?)?.toInt() ?? _kdfIterations;
        final salt = base64Decode(map['salt'] as String);
        final expected = base64Decode(map['hash'] as String);
        final actual = await _deriveKdfBytes(secret, salt, iterations: iter);
        matched = _constantTimeEquals(actual, expected);
      } catch (_) {
        matched = false;
      }
    } else {
      final legacyStored = prefs.getString(_legacyPinHashKey);
      if (legacyStored != null && legacyStored.isNotEmpty) {
        final actual = _legacyHashPin(secret);
        matched = _constantTimeEquals(
          utf8.encode(actual),
          utf8.encode(legacyStored),
        );
        if (matched) {
          // Seamless background upgrade to PBKDF2-HMAC-SHA256!
          await setPin(
            secret,
            type: LockCredentialType.pin4Legacy,
            prefsOverride: prefs,
          );
        }
      }
    }

    if (matched) {
      await prefs.remove(_failedCountKey);
      await prefs.remove(_lockoutUntilMsKey);
      return true;
    }

    final attempts = (prefs.getInt(_failedCountKey) ?? 0) + 1;
    await prefs.setInt(_failedCountKey, attempts);
    final cooldown = cooldownSecondsForAttempts(attempts);
    if (cooldown > 0) {
      final nowMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
      await prefs.setInt(_lockoutUntilMsKey, nowMs + cooldown * 1000);
    }
    return false;
  }

  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric({
    required bool isVi,
    SharedPreferences? prefsOverride,
  }) async {
    try {
      final available = await isBiometricAvailable();
      if (!available) return false;
      final ok = await _localAuth.authenticate(
        localizedReason: isVi
            ? 'Mở khóa nhật ký ảnh Jotlook'
            : 'Unlock your Jotlook photo journal',
      );
      if (ok) {
        final prefs = prefsOverride ?? await SharedPreferences.getInstance();
        await prefs.remove(_failedCountKey);
        await prefs.remove(_lockoutUntilMsKey);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }
}
