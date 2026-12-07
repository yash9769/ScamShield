// lib/services/vault_lock_service.dart
//
// The lock on the Safe Vault, built like a bank app's: the person chooses a
// 4 or 6 digit PIN, may add fingerprint or face unlock, and the vault stays
// shut until one of them is given.
//
// What is stored: a random salt and a PBKDF2-SHA256 hash of the PIN, never the
// PIN itself, in the phone's secure storage. Wrong guesses are counted and
// survive closing the app, and slow down quickly (5 wrong = 30 seconds, then
// longer), because a 4 or 6 digit PIN is only as strong as the limit on
// guesses.
//
// There is no "forgot PIN" email. Like a bank card, a lost PIN cannot be
// looked up: the way back in is fingerprint/face if it was turned on, or
// resetting the vault, which deletes what is in it.

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum BiometricKind { none, fingerprint, face, generic }

sealed class PinResult {
  const PinResult();
}

class PinOk extends PinResult {
  const PinOk();
}

class PinWrong extends PinResult {
  const PinWrong(this.triesBeforeLock);

  /// Wrong guesses left before the vault makes the person wait.
  final int triesBeforeLock;
}

class PinLocked extends PinResult {
  const PinLocked(this.until);
  final DateTime until;
}

class VaultLockService {
  VaultLockService({
    FlutterSecureStorage? storage,
    LocalAuthentication? auth,
    DateTime Function()? clock,
  }) : _storage =
           storage ??
           const FlutterSecureStorage(
             aOptions: AndroidOptions(encryptedSharedPreferences: true),
           ),
       _auth = auth ?? LocalAuthentication(),
       _now = clock ?? DateTime.now;

  final FlutterSecureStorage _storage;
  final LocalAuthentication _auth;
  final DateTime Function() _now;

  static const String _pinKey = 'scamshield_vault_pin_v1';
  static const String _bioKey = 'scamshield_vault_biometric';
  static const String _failKey = 'scamshield_vault_failures';
  static const int _iterations = 20000;

  /// Wrong guesses allowed before the first wait.
  static const int freeTries = 5;

  // ── PIN ───────────────────────────────────────────────────────────────────

  /// Null only when no PIN has been set. A storage that cannot be read throws,
  /// so a keystore hiccup is never mistaken for "no PIN yet" (which would let a
  /// new PIN be chosen over the old one).
  Future<Map<String, dynamic>?> _readPin() async {
    final raw = await _storage.read(key: _pinKey);
    if (raw == null || raw.isEmpty) return null;
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  Future<bool> get isSetUp async => (await _readPin()) != null;

  /// 4 or 6, or null when no PIN has been set.
  Future<int?> get pinLength async => (await _readPin())?['len'] as int?;

  /// Why a PIN is refused, as a translation key, or null when it is fine. A PIN
  /// every phone thief tries first protects nothing.
  static String? weakness(String pin) {
    if (pin.length != 4 && pin.length != 6) return 'vault_weak_len';
    if (RegExp(r'^(\d)\1+$').hasMatch(pin)) {
      return 'vault_weak_same';
    }
    const runs = '0123456789012345678901234567890';
    final down = runs.split('').reversed.join();
    if (runs.contains(pin) || down.contains(pin)) {
      return 'vault_weak_run';
    }
    return null;
  }

  Future<void> setPin(String pin) async {
    final problem = weakness(pin);
    if (problem != null) throw ArgumentError(problem);
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = _pbkdf2(pin, salt, _iterations);
    await _storage.write(
      key: _pinKey,
      value: jsonEncode({
        'len': pin.length,
        'salt': base64Encode(salt),
        'hash': base64Encode(hash),
        'iter': _iterations,
      }),
    );
    await _clearFailures();
  }

  /// Checks a PIN, counting wrong guesses and enforcing waits.
  Future<PinResult> verify(String pin) async {
    final locked = await lockedUntil();
    if (locked != null) return PinLocked(locked);
    final stored = await _readPin();
    if (stored == null) return const PinWrong(freeTries);

    final salt = base64Decode(stored['salt'] as String);
    final expected = base64Decode(stored['hash'] as String);
    final actual = _pbkdf2(pin, salt, (stored['iter'] as int?) ?? _iterations);
    if (_constantTimeEquals(expected, actual)) {
      await _clearFailures();
      return const PinOk();
    }

    final count = (await _readFailures()).count + 1;
    final wait = _waitFor(count);
    await _storage.write(
      key: _failKey,
      value: jsonEncode({
        'count': count,
        'until': wait == null ? null : _now().add(wait).toIso8601String(),
      }),
    );
    if (wait != null) return PinLocked(_now().add(wait));
    return PinWrong(freeTries - (count % freeTries));
  }

  /// 5 wrong: 30 seconds. 10: 5 minutes. 15 or more: 30 minutes, and again
  /// after every further 5.
  static Duration? _waitFor(int failures) {
    if (failures < freeTries || failures % freeTries != 0) return null;
    if (failures == freeTries) return const Duration(seconds: 30);
    if (failures == freeTries * 2) return const Duration(minutes: 5);
    return const Duration(minutes: 30);
  }

  Future<({int count, DateTime? until})> _readFailures() async {
    try {
      final raw = await _storage.read(key: _failKey);
      if (raw == null) return (count: 0, until: null);
      final m = jsonDecode(raw) as Map;
      return (
        count: (m['count'] as int?) ?? 0,
        until: m['until'] == null ? null : DateTime.tryParse('${m['until']}'),
      );
    } catch (_) {
      return (count: 0, until: null);
    }
  }

  /// When the vault will take another guess, or null if it will now.
  Future<DateTime?> lockedUntil() async {
    final until = (await _readFailures()).until;
    if (until != null && until.isAfter(_now())) return until;
    return null;
  }

  Future<void> _clearFailures() async {
    try {
      await _storage.delete(key: _failKey);
    } catch (_) {}
  }

  // ── Fingerprint / face ────────────────────────────────────────────────────

  /// What this phone can do, so the screen can say "face" or "fingerprint"
  /// rather than a vague "biometrics". None when nothing is enrolled.
  Future<BiometricKind> availability() async {
    try {
      if (!await _auth.isDeviceSupported()) return BiometricKind.none;
      final types = await _auth.getAvailableBiometrics();
      if (types.isEmpty) return BiometricKind.none;
      if (types.contains(BiometricType.face)) return BiometricKind.face;
      if (types.contains(BiometricType.fingerprint)) {
        return BiometricKind.fingerprint;
      }
      return BiometricKind.generic;
    } catch (e) {
      debugPrint('VaultLockService.availability failed: $e');
      return BiometricKind.none;
    }
  }

  Future<bool> get biometricEnabled async {
    try {
      return (await _storage.read(key: _bioKey)) == 'true';
    } catch (_) {
      return false;
    }
  }

  /// Asks the phone to confirm it is the owner. Biometric only: falling back
  /// to the phone's own screen PIN would let anyone who knows that PIN, such
  /// as a family member, open a vault the owner meant to lock separately.
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('VaultLockService.authenticate failed: $e');
      return false;
    }
  }

  /// Turning it on must pass one real scan first, so it cannot be left on
  /// without working.
  Future<bool> enableBiometric(String reason) async {
    if (await availability() == BiometricKind.none) return false;
    if (!await authenticate(reason)) return false;
    await _storage.write(key: _bioKey, value: 'true');
    return true;
  }

  Future<void> disableBiometric() async {
    try {
      await _storage.delete(key: _bioKey);
    } catch (_) {}
  }

  /// Removes the PIN, the biometric setting and the guess counter. The vault's
  /// contents are deleted by the caller.
  Future<void> reset() async {
    for (final key in [_pinKey, _bioKey, _failKey]) {
      try {
        await _storage.delete(key: key);
      } catch (_) {}
    }
  }

  // ── Hashing ───────────────────────────────────────────────────────────────

  static Uint8List _pbkdf2(String pin, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    final block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = List<int>.from(block);
    var u = block;
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return Uint8List.fromList(out);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
